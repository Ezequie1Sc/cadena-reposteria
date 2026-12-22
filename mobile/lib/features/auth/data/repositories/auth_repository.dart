import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/error_interceptor.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/session_profile.dart';

class LoginResult {
  const LoginResult({
    required this.accessToken,
    this.refreshToken,
    this.sessionId,
    this.profile,
  });

  final String accessToken;
  final String? refreshToken;
  final String? sessionId;
  final SessionProfile? profile;

  factory LoginResult.fromJson(Map<String, dynamic> data) {
    final rawProfile = data['perfil'];
    return LoginResult(
      accessToken: (data['access_token'] as String?)?.trim() ?? '',
      refreshToken: (data['refresh_token'] as String?)?.trim(),
      sessionId: (data['session_id'] as String?)?.trim(),
      profile: rawProfile is Map<String, dynamic>
          ? SessionProfile.fromJson(rawProfile)
          : null,
    );
  }
}

class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;
  Options? _temporary(String? token) => token == null
      ? null
      : Options(
          headers: {'Authorization': 'Bearer $token'},
          extra: const {'skipAuth': true, 'skipAuthRedirect': true},
          followRedirects: false,
        );

  Future<LoginResult> login({
    required String identifier,
    required String password,
    bool persistentSession = true,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.login,
        data: {
          'identifier': identifier.trim(),
          'password': password,
          'persistent_session': persistentSession,
        },
        options:
            Options(extra: const {'skipAuth': true, 'skipAuthRedirect': true}),
      );
      return LoginResult.fromJson(response.data ?? const <String, dynamic>{});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  String? challengeAudience;

  Future<Map<String, dynamic>> _publicPost(
    String path,
    Map<String, String> body,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        path,
        data: body,
        options: Options(
          followRedirects: false,
          extra: const {'skipAuth': true, 'skipAuthRedirect': true},
        ),
      );
      return response.data ?? const {};
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<void> requestCode(String email, {required bool registration}) async {
    await _publicPost(ApiEndpoints.requestCustomerCode, {
      'email': email.trim().toLowerCase(),
      'proposito': registration ? 'registro' : 'recuperacion',
    });
  }

  Future<String> verifyEmail(String email, String code) async {
    final result = await _publicPost(
      ApiEndpoints.verifyCustomerEmail,
      {'email': email.trim().toLowerCase(), 'codigo': code},
    );
    final proof = result['verificacion'];
    if (proof is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(proof)) {
      throw const FormatException('Verificación incompleta');
    }
    return proof;
  }

  Future<void> resetCustomerPassword(
    String email,
    String code,
    String password,
  ) async {
    await _publicPost(ApiEndpoints.resetCustomerPassword, {
      'email': email.trim().toLowerCase(),
      'codigo': code,
      'password': password,
    });
  }

  /// Solicita un nonce de un solo uso (vigencia 5 min) para Google Sign-In.
  Future<String> requestGoogleChallenge() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.googleChallenge,
        options:
            Options(extra: const {'skipAuth': true, 'skipAuthRedirect': true}),
      );
      final nonce =
          ((response.data ?? const {})['nonce'] as String?)?.trim() ?? '';
      final audience = response.data?['web_client_id'];
      challengeAudience = audience is String &&
              RegExp(r'^[0-9]+-[A-Za-z0-9_-]+[.]apps[.]googleusercontent[.]com$')
                  .hasMatch(audience)
          ? audience
          : null;
      return nonce;
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  /// Intercambia un `id_token` emitido por Google (con nonce vinculado) contra FastAPI V3.5.0.
  Future<LoginResult> authenticateWithGoogle({required String idToken}) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.googleAuth,
        data: {'id_token': idToken},
        options:
            Options(extra: const {'skipAuth': true, 'skipAuthRedirect': true}),
      );
      return LoginResult.fromJson(response.data ?? const <String, dynamic>{});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  /// Vincula explícitamente una cuenta existente con Google tras autenticar con contraseña.
  Future<void> linkGoogleAccount({
    required String idToken,
    String? bearer,
    required String password,
  }) async {
    try {
      await _dio.post<void>(
        ApiEndpoints.googleLink,
        options: _temporary(bearer),
        data: {
          'id_token': idToken,
          'password': password,
        },
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  /// Lista las sesiones persistentes activas de la cuenta (`GET /auth/sessions`).
  Future<List<AuthSessionInfo>> listSessions() async {
    try {
      final response = await _dio.get<List<dynamic>>(ApiEndpoints.sessions);
      return (response.data ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(AuthSessionInfo.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  /// Revoca una sesión específica (`DELETE /auth/sessions/{session_id}`).
  Future<void> revokeSession(String sessionId, {String? bearer}) async {
    try {
      await _dio.delete<void>(
        ApiEndpoints.sessionById(sessionId),
        options: _temporary(bearer),
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<void> register({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
    String? phone,
    String? verification,
  }) async {
    try {
      final payload = <String, dynamic>{
        if (verification != null) 'verificacion': verification,
        'nombre': firstName.trim(),
        'apellido': lastName.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
      };
      final cleanPhone = phone?.trim();
      if (cleanPhone != null && cleanPhone.isNotEmpty) {
        payload['telefono'] = cleanPhone;
      }
      await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.register,
        data: payload,
        options:
            Options(extra: const {'skipAuth': true, 'skipAuthRedirect': true}),
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<SessionProfile> fetchProfile({String? bearer}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.me,
        options: _temporary(bearer),
      );
      return SessionProfile.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<int> ensureCustomerProfile({String? bearer}) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.ensureCustomerProfile,
        options: _temporary(bearer),
      );
      return ((response.data ?? const {})['id'] as num).toInt();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<SessionProfile> updateProfile({
    required String firstName,
    required String lastName,
    String? phone,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        ApiEndpoints.me,
        data: {
          'nombre': firstName.trim(),
          'apellido': lastName.trim(),
          'telefono': phone?.trim().isEmpty == true ? null : phone?.trim(),
        },
      );
      return SessionProfile.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.post<void>(
        ApiEndpoints.changePassword,
        data: {
          'password_actual': currentPassword,
          'password': newPassword,
        },
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<void> logout({String? bearer}) async {
    try {
      await _dio.post<void>(
        ApiEndpoints.logout,
        options: _temporary(bearer) ??
            Options(extra: const {'skipAuthRedirect': true}),
      );
    } on DioException {
      // Aunque falle la red al revocar, siempre se limpia la sesión local.
    }
  }
}
