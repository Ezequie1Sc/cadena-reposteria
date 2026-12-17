import '../../../payments/data/commercial_payment.dart';
import 'package:dio/dio.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/error_interceptor.dart';
import '../../../../core/utils/money.dart';
import '../../domain/entities/quotation.dart';

class PaymentReceiptRecord {
  const PaymentReceiptRecord({
    required this.id,
    required this.saleId,
    required this.amount,
    required this.status,
    required this.provider,
    this.reference,
  });

  final int id;
  final int saleId;
  final Money amount;
  final String status;
  final String provider;
  final String? reference;

  factory PaymentReceiptRecord.fromJson(Map<String, dynamic> json) {
    return PaymentReceiptRecord(
      id: (json['id'] as num).toInt(),
      saleId: (json['venta_id'] as num).toInt(),
      amount: Money.parse(json['monto']),
      status: json['estado'] as String? ?? 'PENDIENTE',
      provider: json['proveedor'] as String? ?? 'MANUAL',
      reference: json['referencia'] as String?,
    );
  }
}

class CheckoutRepository {
  CheckoutRepository(this._dio);
  final Dio _dio;

  Future<Quotation> requestQuotation({
    required String modality,
    required String paymentMethod,
    required List<Map<String, int>> products,
    int? branchId,
    int? addressId,
  }) async {
    try {
      final payload = <String, dynamic>{
        'modalidad': modality,
        'metodo': paymentMethod,
        'productos': products,
        if (modality == 'RECOGIDA' && branchId != null) 'sucursal_id': branchId,
        if (modality == 'DOMICILIO' && addressId != null)
          'domicilio_id': addressId,
      };
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.mobileQuotes,
        data: payload,
      );
      return Quotation.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<int> confirmCheckout({
    required int quotationId,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.mobileCheckout,
        data: {'cotizacion_id': quotationId},
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      return ((response.data ?? const {})['pedido_id'] as num).toInt();
    } on DioException catch (e) {
      final mapped = ErrorInterceptor.mapDioError(e);
      if (mapped.type == AppErrorType.network ||
          mapped.type == AppErrorType.timeout) {
        throw const AppException(
          type: AppErrorType.ambiguousCommercial,
          message:
              'Perdimos la conexión al confirmar tu pedido. No generes otro pedido nuevo: reintenta con la misma operación o revisa Mis pedidos.',
        );
      }
      throw mapped;
    }
  }

  Future<HostedAttempt> checkoutPro(
    int order, {
    String? creationKey,
    int? payment,
  }) async {
    final path = '${ApiEndpoints.mobileOrderTracking(order)}/checkout-pro';
    try {
      final result = creationKey == null
          ? await _dio.get<Map<String, dynamic>>(
              path,
              queryParameters: {if (payment != null) 'pago_id': payment},
            )
          : await _dio.post<Map<String, dynamic>>(
              path,
              data: const {},
              options: Options(headers: {'Idempotency-Key': creationKey}),
            );
      final attempt = HostedAttempt.fromJson(result.data!);
      if (attempt.id <= 0 || (payment != null && attempt.id != payment)) {
        throw const FormatException('El intento no corresponde al pedido.');
      }
      return attempt;
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  Future<PaymentReceiptRecord> registerSpeiPayment({
    required int orderId,
    required Money amount,
    required String reference,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.payments,
        data: {
          'pedido_id': orderId,
          'metodo': 'SPEI',
          'monto': amount.toApiDecimal(),
          'referencia': reference.trim(),
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      return PaymentReceiptRecord.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }
}
