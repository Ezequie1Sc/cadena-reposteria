import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/network/api_endpoints.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/data/repositories/native_payment_repository.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemStorage extends SecureStorageService {
  final Map<String, String> store = {};
  bool failWrites = false;

  @override
  Future<String?> readReference(String key) async => store[key];

  @override
  Future<void> writeReference(String key, String? value) async {
    if (failWrites) throw Exception('storage_write_failed');
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }
}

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
  group('V3.2.2 Aislamiento estricto de ambientes', () {
    test('valida Production y Staging con sus hosts oficiales exactos', () {
      final prod = AppConfig.validateEnvironment(
        envOverride: 'production',
        urlOverride: AppConfig.productionApiUrl,
        nativeFlavor: 'production',
        nativeAppId: AppConfig.productionAppId,
      );
      expect(prod.isValid, isTrue);

      final staging = AppConfig.validateEnvironment(
        envOverride: 'staging',
        urlOverride: AppConfig.stagingApiUrl,
        nativeFlavor: 'staging',
        nativeAppId: AppConfig.stagingAppId,
      );
      expect(staging.isValid, isTrue);
    });

    test(
        'bloquea cruces de ambiente, APP_ENV desconocido, HTTP y credenciales en URL',
        () {
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'production',
          urlOverride: AppConfig.stagingApiUrl,
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'staging',
          urlOverride: AppConfig.productionApiUrl,
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'qa_desconocido',
          urlOverride: AppConfig.productionApiUrl,
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'staging',
          urlOverride: 'http://dulcegestion-staging.onrender.com',
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'production',
          urlOverride: 'https://user:pass@cadena-reposteria.onrender.com',
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'staging',
          urlOverride: AppConfig.stagingApiUrl,
          nativeFlavor: 'production',
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'staging',
          urlOverride: AppConfig.stagingApiUrl,
          nativeAppId: AppConfig.productionAppId,
        ).isValid,
        isFalse,
      );
    });
  });

  group(
      'V3.2.2 FinancialRecoveryJournal — persistencia, aislamiento y seguridad',
      () {
    test(
        'persiste antes del POST, aisla por cuenta y ambiente, y nunca guarda datos sensibles',
        () async {
      final storage = _MemStorage();
      final jProdA = FinancialRecoveryJournal(
        storage,
        10,
        environmentOverride: 'production',
        apiBaseUrlOverride: AppConfig.productionApiUrl,
      );
      final jStgA = FinancialRecoveryJournal(
        storage,
        10,
        environmentOverride: 'staging',
        apiBaseUrlOverride: AppConfig.stagingApiUrl,
      );
      final jStgB = FinancialRecoveryJournal(
        storage,
        20,
        environmentOverride: 'staging',
        apiBaseUrlOverride: AppConfig.stagingApiUrl,
      );

      final entry = FinancialRecoveryEntry(
        idempotencyKey: '10000000-0000-4000-8000-000000000001',
        operationType: FinancialOperationType.nativePayment,
        accountId: 10,
        environment: 'staging',
        apiBaseUrl: AppConfig.stagingApiUrl,
        createdAt: DateTime.utc(2026, 12, 12),
        orderId: 501,
      );

      await jStgA.recordBeforePost(entry);

      expect((await jStgA.listAll()).length, 1);
      expect(await jProdA.listAll(), isEmpty);
      expect(await jStgB.listAll(), isEmpty);

      final rawPersisted = storage.store.values.join(' ');
      expect(rawPersisted, isNot(contains('token')));
      expect(rawPersisted, isNot(contains('cvv')));
      expect(rawPersisted, isNot(contains('pan')));

      await jStgA.updateStatus(
        '10000000-0000-4000-8000-000000000001',
        status: RecoveryEntryStatus.revision,
        paymentId: 51,
      );
      final pending = await jStgA.findPendingForOrder(501);
      expect(pending?.paymentId, 51);
      expect(pending?.isUncertain, isTrue);

      await jStgA.closeConfirmed('10000000-0000-4000-8000-000000000001');
      expect(await jStgA.listAll(), isEmpty);
    });

    test('propaga error si falla la persistencia antes del POST', () async {
      final storage = _MemStorage()..failWrites = true;
      final journal = FinancialRecoveryJournal(
        storage,
        10,
        environmentOverride: 'staging',
        apiBaseUrlOverride: AppConfig.stagingApiUrl,
      );
      await expectLater(
        () => journal.recordBeforePost(
          FinancialRecoveryEntry(
            idempotencyKey: '10000000-0000-4000-8000-000000000002',
            operationType: FinancialOperationType.cardEnrollment,
            accountId: 10,
            environment: 'staging',
            apiBaseUrl: AppConfig.stagingApiUrl,
            createdAt: DateTime.utc(2026, 12, 12),
          ),
        ),
        throwsException,
      );
    });
  });

  group('V3.2.2 Recuperación V3.6.2 — Pagos nativos y registro de tarjetas',
      () {
    test(
        'recoverNativePayment envía Idempotency-Key y parsea FINALIZAR/REVISION',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.path, ApiEndpoints.mobileNativePaymentRecovery(51));
        expect(options.headers['Idempotency-Key'], 'idem-rec-51');
        return ResponseBody.fromString(
          jsonEncode({
            'estado_intento': 'APROBADO',
            'operacion_incierta': false,
            'pago_id': 51,
            'estado': 'APROBADO',
            'estado_pedido': 'CONFIRMADO',
            'estado_reserva': 'APLICADA',
            'accion': 'FINALIZAR',
            'moneda': 'MXN',
            'importe': '125.00',
            'puede_reintentar': false,
            'registro_tarjeta': 'OPERACION_INDEPENDIENTE',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final repo = ApiPaymentGatewayAdapter(dio);
      final rec = await repo.recoverNativePayment(
        orderId: 51,
        idempotencyKey: 'idem-rec-51',
      );
      expect(rec.isCommerciallyConfirmed, isTrue);
      expect(rec.paymentId, 51);
      expect(rec.canRetry, isFalse);
    });

    test(
        'recoverCardEnrollment envía Idempotency-Key y recupera tarjeta confirmada',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.path, ApiEndpoints.mobileWalletCardRecovery);
        expect(options.headers['Idempotency-Key'], 'idem-card-01');
        return ResponseBody.fromString(
          jsonEncode({
            'accion': 'FINALIZAR',
            'estado': 'CONFIRMADA',
            'tarjeta': {
              'id': '10000000-0000-4000-8000-000000000001',
              'tarjeta_sdk': 'mp_card_01',
              'marca': 'visa',
              'ultimos_cuatro': '1234',
              'mes': 12,
              'anio': 2029,
              'predeterminada': true,
              'estado': 'ACTIVA',
            },
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final repo = ApiPaymentGatewayAdapter(dio);
      final rec = await repo.recoverCardEnrollment(
        idempotencyKey: 'idem-card-01',
      );
      expect(rec.isConfirmed, isTrue);
      expect(rec.card?.lastFour, '1234');
      expect(rec.card?.brand, CardBrand.visa);
    });
  });
}
