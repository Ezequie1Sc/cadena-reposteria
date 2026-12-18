import 'package:dio/dio.dart';
import '../errors/app_exception.dart';

/// Traduce respuestas HTTP y errores de red a AppException en español de México.
class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final mapped = mapDioError(err);
    handler.next(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: mapped,
        message: mapped.message,
      ),
    );
  }

  static AppException mapDioError(DioException err) {
    if (err.error is AppException) {
      return err.error as AppException;
    }

    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const AppException(
          type: AppErrorType.timeout,
          message:
              'El servidor tardó demasiado en responder. Si el servicio está iniciando, intenta de nuevo en unos segundos.',
        );
      case DioExceptionType.connectionError:
        return const AppException(
          type: AppErrorType.network,
          message:
              'No pudimos conectarnos con DulceGestión. Verifica tu conexión a internet.',
        );
      case DioExceptionType.cancel:
        return const AppException(
          type: AppErrorType.unknown,
          message: 'La solicitud fue cancelada.',
        );
      case DioExceptionType.badResponse:
        return _mapHttpResponse(err.response, err.requestOptions.path);
      default:
        return const AppException(
          type: AppErrorType.unknown,
          message: 'Ocurrió un problema inesperado. Intenta nuevamente.',
        );
    }
  }

  static AppException _mapHttpResponse(
    Response<dynamic>? response,
    String path,
  ) {
    final status = response?.statusCode ?? 0;
    final data = response?.data;
    String detail = '';
    String? code;
    final fieldErrors = <String, String>{};

    if (data is Map<String, dynamic>) {
      code = data['codigo']?.toString();
      final rawDetail = data['detail'];
      if (rawDetail is String) {
        detail = rawDetail;
      } else if (rawDetail is List) {
        final messages = <String>[];
        for (final item in rawDetail) {
          if (item is Map<String, dynamic>) {
            final msg = item['msg']?.toString() ?? '';
            final loc = item['loc'];
            if (loc is List && loc.isNotEmpty) {
              fieldErrors[loc.last.toString()] = msg;
            }
            if (msg.isNotEmpty) messages.add(msg);
          }
        }
        detail = messages.join('. ');
      }
    }

    final retryAfter =
        int.tryParse(response?.headers.value('retry-after') ?? '');

    switch (status) {
      case 400:
        return AppException(
          type: AppErrorType.validation,
          statusCode: 400,
          code: code,
          message:
              detail.isNotEmpty ? detail : 'Los datos enviados no son válidos.',
          fieldErrors: fieldErrors,
        );
      case 401:
        return AppException(
          type: AppErrorType.unauthorized,
          statusCode: 401,
          message: detail.isNotEmpty
              ? detail
              : 'Tu sesión expiró o las credenciales no son válidas.',
        );
      case 403:
        return AppException(
          type: AppErrorType.forbidden,
          statusCode: 403,
          message: detail.isNotEmpty
              ? detail
              : 'No tienes permiso para realizar esta acción.',
        );
      case 404:
        return AppException(
          type: AppErrorType.notFound,
          statusCode: 404,
          message: detail.isNotEmpty
              ? detail
              : 'No encontramos el recurso solicitado.',
        );
      case 409:
        final lower = detail.toLowerCase();
        final isQuote = lower.contains('cotizaci') ||
            lower.contains('venc') ||
            lower.contains('cambio');
        return AppException(
          type: isQuote ? AppErrorType.quoteExpired : AppErrorType.conflict,
          statusCode: 409,
          code: code,
          message: detail.isNotEmpty
              ? detail
              : 'Las condiciones o existencias cambiaron. Actualiza antes de continuar.',
        );
      case 422:
        return AppException(
          type: AppErrorType.validation,
          statusCode: 422,
          message: detail.isNotEmpty
              ? detail
              : 'Revisa los campos marcados antes de continuar.',
          fieldErrors: fieldErrors,
        );
      case 429:
        return AppException(
          type: AppErrorType.rateLimited,
          statusCode: 429,
          retryAfterSeconds: retryAfter,
          message: retryAfter != null
              ? 'Demasiados intentos. Intenta nuevamente en $retryAfter segundos.'
              : 'Demasiadas solicitudes. Espera un momento e intenta de nuevo.',
        );
      case 503:
        final isRouting = path.contains('/movil/cotizaciones') ||
            detail.toLowerCase().contains('ruta') ||
            detail.toLowerCase().contains('enrutamiento');
        return AppException(
          type: isRouting
              ? AppErrorType.routingUnavailable
              : AppErrorType.serviceUnavailable,
          statusCode: 503,
          message: detail.isNotEmpty
              ? detail
              : (isRouting
                  ? 'El servicio de cálculo de rutas no está disponible por el momento. Puedes elegir recogida en sucursal.'
                  : 'El servicio no está disponible temporalmente. Intenta en unos momentos.'),
        );
      default:
        return AppException(
          type: status >= 500 ? AppErrorType.server : AppErrorType.unknown,
          statusCode: status,
          message: detail.isNotEmpty
              ? detail
              : 'Ocurrió un error en el servidor. Intenta nuevamente más tarde.',
        );
    }
  }
}
