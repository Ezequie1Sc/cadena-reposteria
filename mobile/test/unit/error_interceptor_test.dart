import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/network/error_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ErrorInterceptor', () {
    RequestOptions req(String path) => RequestOptions(path: path);

    test('mapea 409 de cotización vencida a quoteExpired', () {
      final err = DioException(
        requestOptions: req('/movil/checkout'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req('/movil/checkout'),
          statusCode: 409,
          data: {'detail': 'La cotización ha vencido'},
        ),
      );
      final mapped = ErrorInterceptor.mapDioError(err);
      expect(mapped.type, AppErrorType.quoteExpired);
    });

    test('mapea 503 de /movil/cotizaciones a routingUnavailable', () {
      final err = DioException(
        requestOptions: req('/movil/cotizaciones'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req('/movil/cotizaciones'),
          statusCode: 503,
          data: {'detail': 'Servicio de rutas no disponible'},
        ),
      );
      final mapped = ErrorInterceptor.mapDioError(err);
      expect(mapped.type, AppErrorType.routingUnavailable);
    });

    test('extrae Retry-After en HTTP 429', () {
      final headers = Headers.fromMap({
        'retry-after': ['45'],
      });
      final err = DioException(
        requestOptions: req('/auth/login'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req('/auth/login'),
          statusCode: 429,
          headers: headers,
          data: {'detail': 'Demasiados intentos'},
        ),
      );
      final mapped = ErrorInterceptor.mapDioError(err);
      expect(mapped.type, AppErrorType.rateLimited);
      expect(mapped.retryAfterSeconds, 45);
    });
  });
}
