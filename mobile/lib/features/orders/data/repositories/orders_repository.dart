import '../../../../core/errors/app_exception.dart';
import 'package:dio/dio.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/error_interceptor.dart';
import '../../domain/entities/order_tracking.dart';

class OrdersRepository {
  OrdersRepository(this._dio);
  final Dio _dio;

  Future<List<OrderTracking>> getMobileOrders({
    bool? activeOnly,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        ApiEndpoints.mobileOrders,
        queryParameters: {
          if (activeOnly != null) 'activos': activeOnly,
          'limit': limit,
          'offset': offset,
        },
      );
      return (response.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OrderTracking.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<OrderTracking> getOrderTracking(int orderId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.mobileOrderTracking(orderId),
      );
      return OrderTracking.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<DateTime?> cancelOrder(int orderId) async {
    try {
      final response = await _dio
          .post<Map<String, dynamic>>(ApiEndpoints.cancelMyOrder(orderId));
      final data = response.data;
      if (data?['id'] != orderId || data?['estado'] != 'CANCELADO') {
        throw const AppException(
          type: AppErrorType.ambiguousCommercial,
          message:
              'No pudimos verificar la cancelación. Actualiza el seguimiento del pedido.',
        );
      }
      return DateTime.tryParse(data?['updated_at']?.toString() ?? '');
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<void> requestInvoice(
    BillingInfo billing,
    Map<String, String> fields,
    String key,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.invoices,
        data: {
          ...fields,
          'venta_id': billing.saleId,
          'cliente_id': billing.customerId,
        },
        options: Options(
          headers: {'Idempotency-Key': key},
          followRedirects: false,
        ),
      );
      final data = response.data;
      if (data?['venta_id'] != billing.saleId ||
          data?['cliente_id'] != billing.customerId ||
          data?['id'] is! int ||
          !const {'PENDIENTE', 'EMITIDA', 'CANCELADA'}
              .contains(data?['estado'])) {
        throw const AppException(
          type: AppErrorType.ambiguousCommercial,
          message: 'No pudimos confirmar la solicitud. Actualiza tu pedido.',
        );
      }
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<TicketRecord> getTicket(int ticketId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.ticketDetail(ticketId),
      );
      return TicketRecord.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }
}
