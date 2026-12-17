import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/network/api_endpoints.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/data/repositories/native_payment_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemStorage extends SecureStorageService {
  final Map<String, String> store = {};

  @override
  Future<String?> readReference(String key) async => store[key];

  @override
  Future<void> writeReference(String key, String? value) async {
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
  final validContext = 'a' * 64;

  group('V3.2.4 Contrato V3.6.3 — Contexto financiero y resolución REC-01', () {
    test('getFinancialContext consulta GET /movil/pagos/contexto y valida 64 hex',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.path, ApiEndpoints.mobilePaymentContext);
        return ResponseBody.fromString(
          jsonEncode({'contexto': validContext}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final repo = ApiPaymentGatewayAdapter(dio);
      final ctx = await repo.getFinancialContext();
      expect(ctx.isValid, isTrue);
      expect(ctx.contexto, validContext);
    });

    test(
        'resolveNativePayment y resolveCardEnrollment envían Idempotency-Key y X-Financial-Context',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.headers['X-Financial-Context'], validContext);
        expect(options.headers['Idempotency-Key'], isNotEmpty);
        final isCard = options.path == ApiEndpoints.mobileWalletCardResolution;
        return ResponseBody.fromString(
          jsonEncode({
            'contexto': validContext,
            'clave': options.headers['Idempotency-Key'],
            'pedido_id': isCard ? null : 88,
            'estado': 'CERRADA_SIN_ENVIO',
            'accion': 'SOLICITAR_CONSENTIMIENTO',
            'puede_reintentar': true,
            'importe': isCard ? null : '149.00',
            'moneda': isCard ? null : 'MXN',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final repo = ApiPaymentGatewayAdapter(dio);
      final payRes = await repo.resolveNativePayment(
        orderId: 88,
        idempotencyKey: 'uuid-old-pay',
        financialContext: validContext,
      );
      expect(payRes.isClosedWithoutDispatch, isTrue);
      expect(payRes.requiresExplicitConsent, isTrue);
      expect(payRes.pedidoId, 88);

      final cardRes = await repo.resolveCardEnrollment(
        idempotencyKey: 'uuid-old-card',
        financialContext: validContext,
      );
      expect(cardRes.isClosedWithoutDispatch, isTrue);
      expect(cardRes.requiresExplicitConsent, isTrue);
      expect(cardRes.pedidoId, isNull);
    });

    test(
        'REC-01: reemplazo atómico del UUID exige consentimiento explícito y conserva referencia histórica',
        () async {
      final storage = _MemStorage();
      final journal = FinancialRecoveryJournal(
        storage,
        42,
        environmentOverride: 'staging',
        apiBaseUrlOverride: AppConfig.stagingApiUrl,
      );

      const uuid1 = '11111111-1111-4111-8111-111111111111';
      const uuid2 = '22222222-2222-4222-8222-222222222222';

      await journal.recordBeforePost(
        FinancialRecoveryEntry(
          idempotencyKey: uuid1,
          operationType: FinancialOperationType.nativePayment,
          accountId: 42,
          environment: 'staging',
          apiBaseUrl: AppConfig.stagingApiUrl,
          createdAt: DateTime.utc(2026, 12, 12),
          orderId: 99,
          financialContext: validContext,
          status: RecoveryEntryStatus.pending,
        ),
      );
      await journal.updateStatus(uuid1, status: RecoveryEntryStatus.uncertain);

      // Sin consentimiento explícito se bloquea el reemplazo
      await expectLater(
        () => journal.replaceAtomicallyAfterConsent(
          previousIdempotencyKey: uuid1,
          newIdempotencyKey: uuid2,
          financialContext: validContext,
          explicitUserConsent: false,
        ),
        throwsStateError,
      );

      // Con consentimiento explícito se reemplaza atómicamente conservando el historial
      final replaced = await journal.replaceAtomicallyAfterConsent(
        previousIdempotencyKey: uuid1,
        newIdempotencyKey: uuid2,
        financialContext: validContext,
        explicitUserConsent: true,
      );
      expect(replaced.idempotencyKey, uuid2);
      expect(replaced.previousIdempotencyKey, uuid1);
      expect(replaced.financialContext, validContext);
      expect(replaced.status, RecoveryEntryStatus.pending);

      final entries = await journal.listAll();
      expect(entries.length, 1);
      expect(entries.first.idempotencyKey, uuid2);
      expect(entries.first.previousIdempotencyKey, uuid1);
    });
  });
}
