import 'package:dio/dio.dart';
import '../../features/auth/domain/services/external_auth_contract.dart';
import '../config/app_config.dart';
import '../storage/secure_storage_service.dart';
import 'auth_interceptor.dart';
import 'origin_guard.dart';
import 'error_interceptor.dart';

/// Cliente HTTP centralizado sobre Dio.
/// No desactiva la verificación TLS ni registra tokens o contraseñas.
class DioClient {
  DioClient({
    required SecureStorageService secureStorage,
    required void Function() onSessionExpired,
    TokenRefreshAdapter? tokenRefreshAdapter,
    Dio? dio,
  }) : _dio = dio ??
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
    _dio.interceptors.addAll([
      const OriginGuard(),
      AuthInterceptor(
        secureStorage: secureStorage,
        onSessionExpired: onSessionExpired,
        tokenRefreshAdapter: tokenRefreshAdapter,
        retryDio: _dio,
      ),
      ErrorInterceptor(),
    ]);
  }

  final Dio _dio;

  Dio get instance => _dio;
}
