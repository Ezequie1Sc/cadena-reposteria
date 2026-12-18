import '../../../../core/network/origin_guard.dart';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/storage/secure_storage_service.dart';

/// Credencial devuelta por Google Credential Manager en Android lista para
/// intercambiarse contra `POST /auth/google` o `POST /auth/google/link`.
class GoogleIdentityPayload {
  const GoogleIdentityPayload({
    required this.idToken,
    this.accessToken,
    this.email,
    this.displayName,
    this.givenName,
    this.familyName,
  });

  final String idToken;
  final String? accessToken;
  final String? email;
  final String? displayName;
  final String? givenName;
  final String? familyName;
}

/// Par de tokens emitido por el backend FastAPI V3.5.0 tras `POST /auth/refresh`.
class TokenPair {
  const TokenPair({
    required this.accessToken,
    required this.refreshToken,
    this.sessionId,
  });

  final String accessToken;
  final String refreshToken;
  final String? sessionId;
}

/// Contrato desacoplado para Google Sign-In con enlace obligatorio al `nonce`
/// emitido por `POST /auth/google/challenge`.
abstract interface class GoogleSignInAdapter {
  bool get isSupported;

  Future<GoogleIdentityPayload> authenticate({required String nonce});

  Future<void> signOut();
}

/// Contrato desacoplado para renovar el JWT mediante refresh token rotatorio
/// con coordinación single-flight.
abstract interface class TokenRefreshAdapter {
  bool get isSupported;

  Future<TokenPair?> refreshSession();
}

/// Implementación nativa para Android usando AndroidX Credential Manager +
/// `GetGoogleIdOption.Builder().setNonce(nonce)`.
class AndroidGoogleSignInAdapter implements GoogleSignInAdapter {
  const AndroidGoogleSignInAdapter({
    String? serverClientId,
    MethodChannel? channel,
  })  : _serverClientId = serverClientId,
        _channel = channel ?? const MethodChannel('dulcegestion/google_auth');

  final String? _serverClientId;
  final MethodChannel _channel;

  String get _resolvedClientId =>
      (_serverClientId ?? AppConfig.googleWebClientId).trim();

  @override
  bool get isSupported => AppConfig.supportsGoogleSignIn;

  @override
  Future<GoogleIdentityPayload> authenticate({required String nonce}) async {
    final cleanNonce = nonce.trim();
    if (cleanNonce.isEmpty) {
      throw const AppException(
        type: AppErrorType.validation,
        message: 'No se recibió el desafío de seguridad para Google Sign-In.',
      );
    }
    if (_resolvedClientId.isEmpty) {
      throw const AppException(
        type: AppErrorType.serviceUnavailable,
        code: 'google_client_id_missing',
        message:
            'Google Sign-In requiere configurar GOOGLE_WEB_CLIENT_ID en la compilación de la aplicación.',
      );
    }
    if (!isSupported) {
      throw const AppException(
        type: AppErrorType.serviceUnavailable,
        message: 'Google no disponible en este ambiente.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'signIn',
        {
          'serverClientId': _resolvedClientId,
          'nonce': cleanNonce,
        },
      );
      final idToken = (raw?['idToken'] as String?)?.trim() ?? '';
      if (idToken.isEmpty) {
        throw const AppException(
          type: AppErrorType.unauthorized,
          message: 'No se recibió una credencial válida de Google.',
        );
      }
      return GoogleIdentityPayload(
        idToken: idToken,
        email: raw?['email'] as String?,
        displayName: raw?['displayName'] as String?,
        givenName: raw?['givenName'] as String?,
        familyName: raw?['familyName'] as String?,
      );
    } on PlatformException catch (e) {
      switch (e.code) {
        case 'cancelled':
          throw const AppException(
            type: AppErrorType.unknown,
            code: 'google_cancelled',
            message: 'Inicio de sesión con Google cancelado.',
          );
        case 'no_credentials':
          throw const AppException(
            type: AppErrorType.notFound,
            code: 'google_no_credentials',
            message:
                'No encontramos una cuenta de Google disponible en este dispositivo.',
          );
        case 'missing_config':
          throw const AppException(
            type: AppErrorType.serviceUnavailable,
            code: 'google_client_id_missing',
            message:
                'Falta configurar GOOGLE_WEB_CLIENT_ID para continuar con Google.',
          );
        default:
          throw AppException(
            type: AppErrorType.unauthorized,
            code: e.code,
            message: e.message ??
                'No pudimos completar la autenticación con Google. Intenta de nuevo.',
          );
      }
    } on MissingPluginException {
      throw const AppException(
        type: AppErrorType.serviceUnavailable,
        code: 'google_platform_unsupported',
        message:
            'El acceso con Google está disponible únicamente en dispositivos Android compatibles.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _channel.invokeMethod<void>('signOut');
    } catch (_) {
      // No bloquea el cierre de sesión local si el canal no está disponible.
    }
  }
}

/// Adaptador de respaldo seguro cuando el acceso con Google se deshabilita explícitamente.
class UnsupportedGoogleSignInAdapter implements GoogleSignInAdapter {
  const UnsupportedGoogleSignInAdapter();

  @override
  bool get isSupported => false;

  @override
  Future<GoogleIdentityPayload> authenticate({required String nonce}) async {
    throw const AppException(
      type: AppErrorType.forbidden,
      message:
          'El inicio de sesión con Google no está habilitado en este entorno.',
    );
  }

  @override
  Future<void> signOut() async {}
}

/// Adaptador real de renovación de sesión sobre `POST /auth/refresh` con
/// coordinación single-flight y protección contra reutilización de tokens.
class ApiTokenRefreshAdapter implements TokenRefreshAdapter {
  ApiTokenRefreshAdapter({
    required SecureStorageService secureStorage,
    Dio? refreshDio,
  })  : _secureStorage = secureStorage,
        _refreshDio = refreshDio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.apiBaseUrl,
                connectTimeout: AppConfig.connectTimeout,
                receiveTimeout: AppConfig.receiveTimeout,
                sendTimeout: AppConfig.sendTimeout,
                headers: const {
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            ) {
    if (refreshDio == null) _refreshDio.interceptors.add(const OriginGuard());
  }

  final SecureStorageService _secureStorage;
  final Dio _refreshDio;
  Future<TokenPair?>? _inFlight;
  int? _refreshGeneration;

  @override
  bool get isSupported => AppConfig.supportsRefreshTokens;

  @override
  Future<TokenPair?> refreshSession() {
    if (!isSupported) return Future.value(null);
    final active = _inFlight;
    final generation = _secureStorage.generation;
    if (active != null && _refreshGeneration == generation) return active;
    _refreshGeneration = generation;

    final future = _performSingleFlightRefresh().whenComplete(() {
      if (_refreshGeneration == generation) _inFlight = null;
    });
    _inFlight = future;
    return future;
  }

  Future<TokenPair?> _performSingleFlightRefresh() async {
    final generation = _secureStorage.generation;
    String? refreshToken;
    try {
      refreshToken = await _secureStorage.consumeRefresh(generation);
    } catch (_) {
      return null;
    }
    if (refreshToken == null || refreshToken.trim().isEmpty) {
      return null;
    }

    try {
      final response = await _refreshDio.post<Map<String, dynamic>>(
        ApiEndpoints.refresh,
        data: {'refresh_token': refreshToken.trim()},
        options: Options(
          extra: const {'skipAuth': true, 'skipAuthRedirect': true},
        ),
      );
      final data = response.data ?? const <String, dynamic>{};
      final accessToken = (data['access_token'] as String?)?.trim() ?? '';
      final nextRefreshToken = (data['refresh_token'] as String?)?.trim() ?? '';
      final sessionId = (data['session_id'] as String?)?.trim();

      if (accessToken.isEmpty ||
          nextRefreshToken.isEmpty ||
          nextRefreshToken == refreshToken) {
        return null;
      }

      if (!await _secureStorage.commitRotation(
        generation,
        accessToken,
        nextRefreshToken,
        sessionId,
      )) {
        return null;
      }
      return TokenPair(
        accessToken: accessToken,
        refreshToken: nextRefreshToken,
        sessionId: sessionId,
      );
    } catch (_) {
      return null;
    }
  }
}

class UnsupportedTokenRefreshAdapter implements TokenRefreshAdapter {
  const UnsupportedTokenRefreshAdapter();

  @override
  bool get isSupported => false;

  @override
  Future<TokenPair?> refreshSession() async => null;
}

final googleSignInAdapterProvider = Provider<GoogleSignInAdapter>(
  (_) => const AndroidGoogleSignInAdapter(),
);
