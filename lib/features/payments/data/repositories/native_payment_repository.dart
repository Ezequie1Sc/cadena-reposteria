import 'package:dio/dio.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/error_interceptor.dart';
import '../../domain/entities/saved_card.dart';
import '../../domain/entities/three_ds_challenge.dart';
import '../../domain/services/payment_gateway_adapter.dart';

/// Repositorio real conectado al contrato definitivo de FastAPI V3.6.0.
/// Nunca invoca webhooks, nunca envía PAN/CVV y exige Idempotency-Key UUID
/// en operaciones mutables.
class ApiPaymentGatewayAdapter implements PaymentGatewayAdapter {
  ApiPaymentGatewayAdapter(this._dio, {this.generation});
  final int Function()? generation;
  Options _options([String? key, String? context]) => Options(
        headers: {
          if (key != null) 'Idempotency-Key': key,
          if (context != null) 'X-Financial-Context': context,
        },
        extra: {if (generation != null) 'financialGeneration': generation!()},
      );

  final Dio _dio;

  @override
  Future<NativePaymentCapabilities> getCapabilities() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.mobilePaymentCapabilities,
        options: _options(),
      );
      return NativePaymentCapabilities.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<List<SavedCard>> listSavedCards() async {
    try {
      final response = await _dio.get<List<dynamic>>(
        ApiEndpoints.mobileWalletCards,
        options: _options(),
      );
      final rows = response.data ?? const <dynamic>[];
      return rows
          .whereType<Map<String, dynamic>>()
          .map(SavedCard.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<SavedCard> saveTokenizedCard({
    required String cardToken,
    required String idempotencyKey,
    required String financialContext,
    bool setAsDefault = false,
  }) async {
    try {
      // El perfil Sandbox exige X-Financial-Context también en altas (409 sin él).
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.mobileWalletCards,
        data: <String, dynamic>{
          'token': cardToken,
          'consentimiento': true,
        },
        options: _options(idempotencyKey, financialContext),
      );
      final saved = SavedCard.fromJson(
        response.data ?? const <String, dynamic>{},
      );
      if (setAsDefault && !saved.isDefault && saved.id.isNotEmpty) {
        await setDefaultCard(saved.id);
        return saved.copyWith(isDefault: true);
      }
      return saved;
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<void> setDefaultCard(String cardId) async {
    try {
      await _dio.put<void>(
        ApiEndpoints.mobileWalletCardDefault(cardId),
        options: _options(),
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<void> deleteSavedCard(String cardId) async {
    try {
      await _dio.delete<void>(
        ApiEndpoints.mobileWalletCardById(cardId),
        options: _options(),
      );
    } on DioException catch (e) {
      final mapped = ErrorInterceptor.mapDioError(e);
      if (mapped.type == AppErrorType.timeout ||
          mapped.type == AppErrorType.network) {
        throw const AppException(
          type: AppErrorType.ambiguousCommercial,
          code: 'card_delete_uncertain',
          message:
              'No pudimos confirmar si la tarjeta se eliminó. Actualiza tu cartera antes de intentar de nuevo.',
        );
      }
      throw mapped;
    }
  }

  @override
  Future<NativePaymentResponse> payWithCard({
    required int orderId,
    required String cardToken,
    required String brandWireId,
    required CardPaymentType type,
    required String idempotencyKey,
    required String financialContext,
    String? savedCardId,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.mobileNativePayments(orderId),
        data: <String, dynamic>{
          'token': cardToken,
          'marca': brandWireId,
          'tipo': type.wireValue,
          if (savedCardId != null && savedCardId.isNotEmpty)
            'tarjeta_id': savedCardId,
        },
        options: _options(idempotencyKey, financialContext),
      );
      return NativePaymentResponse.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      final mapped = ErrorInterceptor.mapDioError(e);
      if (mapped.type == AppErrorType.timeout ||
          mapped.type == AppErrorType.network) {
        throw const AppException(
          type: AppErrorType.ambiguousCommercial,
          code: 'native_payment_uncertain_without_pid',
          message:
              'Perdimos la conexión al procesar tu pago. Bloqueamos nuevos cobros sobre este pedido para evitar cargos duplicados.',
        );
      }
      throw mapped;
    }
  }

  @override
  Future<NativePaymentResponse> checkPaymentStatus({
    required int orderId,
    required int paymentId,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.mobileNativePaymentDetail(orderId, paymentId),
        options: _options(),
      );
      return NativePaymentResponse.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<NativePaymentRecoveryResponse> recoverNativePayment({
    required int orderId,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.mobileNativePaymentRecovery(orderId),
        options: _options(idempotencyKey),
      );
      return NativePaymentRecoveryResponse.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<CardEnrollmentRecoveryResponse> recoverCardEnrollment({
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.mobileWalletCardRecovery,
        options: _options(idempotencyKey),
      );
      return CardEnrollmentRecoveryResponse.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<FinancialContextResponse> getFinancialContext() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.mobilePaymentContext,
        options: _options(),
      );
      return FinancialContextResponse.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<FinancialResolutionResponse> resolveNativePayment({
    required int orderId,
    required String idempotencyKey,
    required String financialContext,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.mobileNativePaymentResolution(orderId),
        options: _options(idempotencyKey, financialContext),
      );
      return FinancialResolutionResponse.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<FinancialResolutionResponse> resolveCardEnrollment({
    required String idempotencyKey,
    required String financialContext,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.mobileWalletCardResolution,
        options: _options(idempotencyKey, financialContext),
      );
      return FinancialResolutionResponse.fromJson(
        response.data ?? const <String, dynamic>{},
      );
    } on DioException catch (e) {
      throw ErrorInterceptor.mapDioError(e);
    }
  }

  @override
  Future<ThreeDsChallengeResult> requestThreeDsChallenge({
    required int orderId,
    required int paymentId,
    required String idempotencyKey,
  }) async {
    // Cliente autenticado de la app: OriginGuard fija el origen exacto del
    // backend, exige HTTPS y rechaza redirecciones. El Bearer nunca sale de
    // esta petición ni se entrega a la vista nativa.
    final base = _options(idempotencyKey);
    try {
      final response = await _dio.post<List<int>>(
        ApiEndpoints.mobileNativePaymentThreeDs(orderId, paymentId),
        options: base.copyWith(
          responseType: ResponseType.bytes,
          followRedirects: false,
          maxRedirects: 0,
          headers: {
            ...?base.headers,
            'Accept': 'text/html, application/json',
            'Cache-Control': 'no-store',
          },
        ),
      );
      return ThreeDsChallengePage.classify(
        statusCode: response.statusCode ?? 0,
        headers: response.headers.map,
        body: response.data ?? const <int>[],
        now: DateTime.now().toUtc(),
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null) return ThreeDsChallengeRejected.fromStatus(status);
      // Desconexión o timeout: conservar el UUID y mostrar verificación pendiente.
      return const ThreeDsChallengeRejected(ThreeDsRejection.unavailable);
    }
  }
}
