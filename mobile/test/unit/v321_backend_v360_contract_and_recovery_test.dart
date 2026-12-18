import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/network/api_endpoints.dart';
import 'package:dulcegestion_mobile/features/payments/data/repositories/native_payment_repository.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  group('V3.2.1 Contrato OpenAPI V3.6.0 — Capacidades, Cartera y Pagos Nativos',
      () {
    test('parsea PaymentCapabilities con 3DS bloqueado (NO_DISPONIBLE)', () {
      final disabled = NativePaymentCapabilities.fromJson({
        'checkout_pro': true,
        'pagos_nativos': false,
        'tarjetas_guardadas': false,
        'marcas': <String>[],
        'autenticacion_adicional': 'NO_DISPONIBLE',
        'public_key': null,
      });
      expect(disabled.checkoutProAvailable, isTrue);
      expect(disabled.nativePaymentsEnabled, isFalse);
      expect(disabled.savedCardsEnabled, isFalse);
      expect(disabled.isThreeDsAvailable, isFalse);
      expect(disabled.canInitializeSdk, isFalse);

      final enabled = NativePaymentCapabilities.fromJson({
        'checkout_pro': true,
        'pagos_nativos': true,
        'tarjetas_guardadas': true,
        'marcas': ['visa', 'master', 'amex'],
        'autenticacion_adicional': 'NO_DISPONIBLE',
        'public_key': 'TEST-public-key-mx',
      });
      expect(enabled.canInitializeSdk, isTrue);
      expect(enabled.supportedBrands, ['visa', 'master', 'amex']);
      expect(enabled.isThreeDsAvailable, isFalse);
    });

    test('parsea SavedCard V3.6.0 distinguiendo ACTIVA y ELIMINACION_INCIERTA',
        () {
      final active = SavedCard.fromJson({
        'id': '11111111-1111-1111-1111-111111111111',
        'tarjeta_sdk': 'mp_card_999',
        'marca': 'visa',
        'ultimos_cuatro': '4242',
        'mes': 12,
        'anio': 2029,
        'predeterminada': true,
        'estado': 'ACTIVA',
      });
      expect(active.id, '11111111-1111-1111-1111-111111111111');
      expect(active.sdkCardId, 'mp_card_999');
      expect(active.brand, CardBrand.visa);
      expect(active.isDefault, isTrue);
      expect(active.isUsable, isTrue);

      final uncertain = SavedCard.fromJson({
        'id': '22222222-2222-2222-2222-222222222222',
        'tarjeta_sdk': 'mp_card_888',
        'marca': 'master',
        'ultimos_cuatro': '8910',
        'mes': 8,
        'anio': 2029,
        'predeterminada': false,
        'estado': 'ELIMINACION_INCIERTA',
      });
      expect(uncertain.isDeletionUncertain, isTrue);
      expect(uncertain.isUsable, isFalse);
    });

    test(
        'NativePaymentResponse distingue confirmación comercial, pago en revisión y estados desconocidos',
        () {
      final confirmed = NativePaymentResponse.fromJson({
        'pago_id': 101,
        'estado': 'APROBADO',
        'estado_pedido': 'CONFIRMADO',
        'estado_reserva': 'APLICADA',
        'accion': 'FINALIZAR',
        'moneda': 'MXN',
        'importe': '126.00',
        'puede_reintentar': false,
        'registro_tarjeta': 'OPERACION_INDEPENDIENTE',
      });
      expect(confirmed.isCommerciallyConfirmed, isTrue);
      expect(confirmed.isApprovedPendingReview, isFalse);

      final approvedInReview = NativePaymentResponse.fromJson({
        'pago_id': 102,
        'estado': 'APROBADO',
        'estado_pedido': 'EN_REVISION',
        'estado_reserva': 'ACTIVA',
        'accion': 'REVISION',
        'moneda': 'MXN',
        'importe': '126.00',
        'puede_reintentar': false,
      });
      expect(approvedInReview.isCommerciallyConfirmed, isFalse);
      expect(approvedInReview.isApprovedPendingReview, isTrue);
    });

    test(
        'timeout en POST /movil/pedidos/{oid}/pagos-nativos lanza ambiguousCommercial (bloqueo sin pid)',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.path, ApiEndpoints.mobileNativePayments(77));
        expect(options.headers['Idempotency-Key'], 'idem-uuid-1');
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      });

      final repo = ApiPaymentGatewayAdapter(dio);
      await expectLater(
        () => repo.payWithCard(
          orderId: 77,
          cardToken: 'tok_ephemeral_1234567890',
          brandWireId: 'visa',
          type: CardPaymentType.creditCard,
          financialContext: 'a' * 64,
          idempotencyKey: 'idem-uuid-1',
        ),
        throwsA(
          isA<AppException>()
              .having((e) => e.type, 'type', AppErrorType.ambiguousCommercial)
              .having(
                (e) => e.code,
                'code',
                'native_payment_uncertain_without_pid',
              ),
        ),
      );
    });

    test(
        'timeout en DELETE tarjeta lanza ambiguousCommercial (eliminación incierta)',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.path, ApiEndpoints.mobileWalletCardById('card-uuid-1'));
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        );
      });

      final repo = ApiPaymentGatewayAdapter(dio);
      await expectLater(
        () => repo.deleteSavedCard('card-uuid-1'),
        throwsA(
          isA<AppException>()
              .having((e) => e.type, 'type', AppErrorType.ambiguousCommercial)
              .having((e) => e.code, 'code', 'card_delete_uncertain'),
        ),
      );
    });
  });
}
