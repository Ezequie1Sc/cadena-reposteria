import 'package:dio/dio.dart';

import '../../features/auth/domain/services/external_auth_contract.dart';
import '../config/app_config.dart';
import '../storage/secure_storage_service.dart';
import 'api_endpoints.dart';

/// Adjunta el token Bearer únicamente al host autorizado del backend FastAPI.
/// Nunca envía el token a dominios externos (por ejemplo, almacenamiento de imágenes).
/// Coordina la renovación single-flight en respuestas 401, reintenta únicamente
/// operaciones seguras/idempotentes y evita múltiples redirecciones simultáneas.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required SecureStorageService secureStorage,
    required void Function() onSessionExpired,
    TokenRefreshAdapter? tokenRefreshAdapter,
    Dio? retryDio,
  })  : _secureStorage = secureStorage,
        _onSessionExpired = onSessionExpired,
        _tokenRefreshAdapter = tokenRefreshAdapter,
        _retryDio = retryDio;

  final SecureStorageService _secureStorage;
  final void Function() _onSessionExpired;
  final TokenRefreshAdapter? _tokenRefreshAdapter;
  final Dio? _retryDio;

  static final Uri _apiOrigin = Uri.parse(AppConfig.apiBaseUrl);
  String? _lastExpiredToken;

  static const Set<String> _nonRefreshableAuthPaths = {
    ApiEndpoints.login,
    ApiEndpoints.register,
    ApiEndpoints.refresh,
    ApiEndpoints.googleChallenge,
    ApiEndpoints.googleAuth,
    ApiEndpoints.logout,
  };

  bool _isAuthorizedBackendRequest(RequestOptions options) {
    final uri = options.uri;
    if (!uri.hasScheme) return true;
    return uri.scheme == _apiOrigin.scheme &&
        uri.host == _apiOrigin.host &&
        uri.port == _apiOrigin.port;
  }

  /// Protege operaciones comerciales mutables que no deben re-ejecutarse de forma
  /// silenciosa tras un 401 sin control explícito del usuario o del diario de compra.
  static bool isSafeToAutoRetry(RequestOptions options) {
    final method = options.method.toUpperCase();
    if (method == 'GET' || method == 'HEAD' || method == 'OPTIONS') {
      return true;
    }
    final path = options.path;
    if (method == 'DELETE' && path.startsWith(ApiEndpoints.sessions)) {
      return true;
    }
    if (method == 'PATCH' && path == ApiEndpoints.me) {
      return true;
    }
    if (method == 'POST' && path == ApiEndpoints.mobileQuotes) {
      return true;
    }
    if (method == 'POST' && path == ApiEndpoints.ensureCustomerProfile) {
      return true;
    }
    return false;
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final skipAuth = options.extra['skipAuth'] == true;
    if (!skipAuth && _isAuthorizedBackendRequest(options)) {
      try {
        final generation = _secureStorage.generation;
        if (options.extra.containsKey('financialGeneration') &&
            options.extra['financialGeneration'] != generation) {
          handler.reject(DioException(requestOptions: options));
          return;
        }
        if (options.extra['_retriedAfterRefresh'] == true &&
            options.extra['sessionGeneration'] != generation) {
          handler.reject(DioException(requestOptions: options));
          return;
        }
        options.extra['sessionGeneration'] = generation;
        final token = await _secureStorage.readAccessToken();
        if (generation != _secureStorage.generation ||
            (options.extra['_retriedAfterRefresh'] == true && token == null)) {
          handler.reject(DioException(requestOptions: options));
          return;
        }
        if (token != null && token.isNotEmpty) {
          if (_lastExpiredToken != null && _lastExpiredToken != token) {
            _lastExpiredToken = null;
          }
          options.headers['Authorization'] = 'Bearer $token';
        }
      } catch (_) {
        handler.reject(DioException(requestOptions: options));
        return;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final sentAuthorization = options.headers['Authorization'];
    final alreadyRetried = options.extra['_retriedAfterRefresh'] == true;
    final isAuthPath = _nonRefreshableAuthPaths.contains(options.path);

    if (err.response?.statusCode == 401 &&
        options.extra['skipAuthRedirect'] != true &&
        !isAuthPath &&
        _isAuthorizedBackendRequest(options) &&
        sentAuthorization is String &&
        options.extra['sessionGeneration'] == _secureStorage.generation) {
      if (!alreadyRetried &&
          AppConfig.supportsRefreshTokens &&
          (_tokenRefreshAdapter?.isSupported ?? false)) {
        String? currentTokenBeforeRefresh;
        try {
          currentTokenBeforeRefresh = await _secureStorage.readAccessToken();
        } catch (_) {}

        // Si otra petición ya renovó el token mientras esta estaba en vuelo,
        // usar el token nuevo sin volver a rotar.
        String? freshAccessToken;
        if (options.extra['sessionGeneration'] != _secureStorage.generation ||
            currentTokenBeforeRefresh == null) {
          handler.next(err);
          return;
        }
        if (currentTokenBeforeRefresh.isNotEmpty &&
            sentAuthorization != 'Bearer $currentTokenBeforeRefresh') {
          freshAccessToken = currentTokenBeforeRefresh;
        } else {
          TokenPair? refreshed;
          try {
            refreshed = await _tokenRefreshAdapter!.refreshSession();
          } catch (_) {
            handler.next(err);
            return;
          }
          if (refreshed != null && refreshed.accessToken.isNotEmpty) {
            freshAccessToken = refreshed.accessToken;
          }
        }

        if (freshAccessToken != null && freshAccessToken.isNotEmpty) {
          _lastExpiredToken = null;
          if (_retryDio != null && isSafeToAutoRetry(options)) {
            try {
              final retryOptions = options.copyWith(
                headers: {
                  ...options.headers,
                  'Authorization': 'Bearer $freshAccessToken',
                },
                extra: {
                  ...options.extra,
                  '_retriedAfterRefresh': true,
                },
              );
              final response = await _retryDio.fetch<dynamic>(retryOptions);
              handler.resolve(response);
              return;
            } on DioException catch (retryErr) {
              handler.next(retryErr);
              return;
            }
          }
          // Para operaciones comerciales mutables no reintentadas automáticamente,
          // no cerramos sesión porque el token ya se renovó: devolvemos el error
          // para que el flujo comercial decida con seguridad.
          handler.next(err);
          return;
        }
      }

      String? currentToken;
      try {
        currentToken = await _secureStorage.readAccessToken();
      } catch (_) {
        // Conserva el error HTTP original si el almacenamiento no responde.
      }
      if (options.extra['sessionGeneration'] == _secureStorage.generation &&
          currentToken != null &&
          sentAuthorization == 'Bearer $currentToken' &&
          _lastExpiredToken != currentToken) {
        _lastExpiredToken = currentToken;
        _onSessionExpired();
      }
    }
    handler.next(err);
  }
}
