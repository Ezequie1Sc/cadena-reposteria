import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/network/api_endpoints.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/data/repositories/native_payment_repository.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dulcegestion_mobile/core/network/origin_guard.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_coordinator.dart';
import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';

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

const cardId = '10000000-0000-4000-8000-000000000005';
const card = {
  'id': cardId,
  'tarjeta_sdk': 'sdkRef',
  'estado': 'ACTIVA',
  'marca': 'master',
  'mes': 12,
  'anio': 2099,
  'ultimos_cuatro': '1234',
  'predeterminada': false,
};
const success = {
  'pago_id': 9,
  'estado': 'APROBADO',
  'estado_pedido': 'CONFIRMADO',
  'estado_reserva': 'APLICADA',
  'accion': 'FINALIZAR',
  'importe': '12.00',
  'moneda': 'MXN',
  'puede_reintentar': false,
  'operacion_incierta': false,
  'estado_intento': 'APROBADO',
  'registro_tarjeta': 'OPERACION_INDEPENDIENTE',
};

class _Bridge extends NativePaymentBridge {
  String brand = 'master', type = 'debit_card';
  String? sdk;
  bool cancel = false;
  int calls = 0;
  @override
  Future<Map<String, String>?> launchSecureCardCapture({
    required String publicKey,
    required String mode,
    String amountLabel = '',
    String sdkCardId = '',
    String lastFour = '',
    bool offerSave = false,
  }) async {
    sdk = sdkCardId;
    calls++;
    return cancel
        ? null
        : {
            'token': 'syntheticFixtureToken$calls',
            'brand': brand,
            'type': type,
            'mode': mode,
          };
  }
}

class _ReadFailure extends _MemStorage {
  @override
  Future<String?> readReference(String key) async => throw Exception();
}

void main() {
  for (final env in ['production', 'staging']) {
    test('Identidad Android y defines exactos $env', () {
      final qa = env == 'staging';
      final id = qa ? AppConfig.stagingAppId : AppConfig.productionAppId;
      final url = qa ? AppConfig.stagingApiUrl : AppConfig.productionApiUrl;
      final info = {
        'packageName': id,
        'applicationId': id,
        'flavor': env,
        'flavorEnv': env,
        'authorizedApiUrl': url,
      };
      expect(AppConfig.matchesAndroid(info, env: env, url: url), isTrue);
      expect(
        AppConfig.matchesAndroid(
          info,
          env: qa ? 'production' : 'staging',
          url: qa ? AppConfig.productionApiUrl : AppConfig.stagingApiUrl,
        ),
        isFalse,
      );
      for (final key in info.keys) {
        expect(
          AppConfig.matchesAndroid(
            {...info, key: 'otro'},
            env: env,
            url: url,
          ),
          isFalse,
        );
      }
      for (final bad in [
        '',
        '$url/',
        '$url:443',
        '$url:8000',
        '$url?x',
        '$url#x',
        url.replaceFirst('https', 'http'),
        url.replaceFirst('//', '//abc@'),
      ]) {
        expect(AppConfig.matchesAndroid(info, env: env, url: bad), isFalse);
      }
    });
  }
  test('Origen externo y configuración ausente nunca llegan al transporte',
      () async {
    var calls = 0;
    for (final base in ['', AppConfig.stagingApiUrl]) {
      final dio = Dio(BaseOptions(baseUrl: base))
        ..interceptors.add(OriginGuard(base: base));
      dio.httpClientAdapter = _StubAdapter((o) async {
        calls++;
        expect(o.followRedirects, isFalse);
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': [AppConfig.productionApiUrl],
          },
        );
      });
      await expectLater(
        dio.get<dynamic>(AppConfig.productionApiUrl),
        throwsA(isA<DioException>()),
      );
      expect(calls, 0);
      if (base.isNotEmpty) {
        await expectLater(
          dio.get<dynamic>('/auth/me'),
          throwsA(isA<DioException>()),
        );
      }
    }
    expect(calls, 1);
  });
  for (final field in [
    'estado_pedido',
    'estado_reserva',
    'estado',
    'accion',
    'operacion_incierta',
    'estado_intento',
    'moneda',
    'importe',
    'puede_reintentar',
  ]) {
    test('Sin éxito ante $field ausente o incompatible', () {
      for (final val in [
        null,
        'PENDIENTE',
        'REVISION',
        'CONSULTAR',
        'ACTIVA',
        'VENCIDA',
        'DESCONOCIDO',
      ]) {
        final json = <String, dynamic>{...success, field: val};
        expect(
          NativePaymentRecoveryResponse.fromJson(json).isCommerciallyConfirmed,
          isFalse,
        );
        if (!['estado_intento', 'operacion_incierta'].contains(field)) {
          expect(
            NativePaymentResponse.fromJson(json).isCommerciallyConfirmed,
            isFalse,
          );
        }
      }
    });
  }
  late _MemStorage storage;
  late _Bridge bridge;
  late List<RequestOptions> posts;
  late List<String> keys;
  late Map<String, dynamic> caps;
  late Map<String, dynamic> recovery;
  late bool active, lost;
  late int code;
  late bool recorded;
  setUp(() {
    storage = _MemStorage();
    bridge = _Bridge();
    posts = [];
    keys = [];
    active = true;
    lost = false;
    recorded = false;
    code = 200;
    recovery = {...success};
    caps = {
      'pagos_nativos': true,
      'tarjetas_guardadas': true,
      'checkout_pro': false,
      'marcas': ['visa', 'master'],
      'public_key': 'synthetic',
      'autenticacion_adicional': 'NO_DISPONIBLE',
    };
  });
  FinancialCoordinator make([int account = 8]) {
    final journal = FinancialRecoveryJournal(
      storage,
      account,
      environmentOverride: 'staging',
      apiBaseUrlOverride: AppConfig.stagingApiUrl,
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'));
    dio.httpClientAdapter = _StubAdapter((o) async {
      ResponseBody body(Object data, [int status = 200]) =>
          ResponseBody.fromString(
            jsonEncode(data),
            status,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
      if (o.path.endsWith('contexto')) return body({'contexto': 'a' * 64});
      if (o.path.endsWith('capacidades')) return body(caps);
      final key = o.headers['Idempotency-Key'] as String?;
      if (key != null) keys.add(key);
      if (o.method == 'POST') {
        posts.add(o);
        recorded =
            (await journal.listAll()).any((e) => e.idempotencyKey == key);
        if (lost) {
          throw DioException(
            requestOptions: o,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return body(o.path.endsWith('tarjetas') ? card : success);
      }
      if (o.path.endsWith('recuperacion')) {
        return body(
          o.path.contains('cartera')
              ? {
                  'accion': 'FINALIZAR',
                  'estado': 'CONFIRMADA',
                  'tarjeta': card,
                }
              : recovery,
          code,
        );
      }
      return body([card]);
    });
    return FinancialCoordinator(
      journal,
      ApiPaymentGatewayAdapter(dio),
      bridge,
      () => active,
    );
  }

  Future<PaymentOutcome> pay({
    String? saved,
    bool confirm = true,
    bool retry = false,
  }) =>
      make().pay(
        order: 42,
        amount: '12.00',
        confirmed: confirm,
        cardId: saved,
        retry: retry,
      );
  for (final saved in [null, cardId]) {
    test(
        'Modalidad durable y POST nativo con tarjeta ${saved == null ? 'nueva' : 'guardada'}',
        () async {
      final mode =
          saved == null ? PurchaseMode.newCard : PurchaseMode.savedCard;
      final op = PurchaseReference.begin(
        5,
        'MERCADO_PAGO',
        '',
        mode: mode,
        cardId: saved,
      ).withIds(order: 42);
      final restored = PurchaseReference.decode(op.encode());
      expect(restored.effectiveMode, mode);
      expect(restored.cardId, saved);
      expect(await pay(confirm: false), PaymentOutcome.ready);
      expect(posts, isEmpty);
      expect(await pay(saved: saved), PaymentOutcome.approved);
      expect(recorded, isTrue);
      expect(posts.single.path, ApiEndpoints.mobileNativePayments(42));
      expect(posts.single.headers['X-Financial-Context'], 'a' * 64);
      expect(
        (await make().journal.findPendingForOrder(42))?.financialContext,
        'a' * 64,
      );
      expect(posts.single.data, {
        'marca': 'master',
        'tipo': 'debit_card',
        'token': 'syntheticFixtureToken1',
        if (saved != null) 'tarjeta_id': saved,
      });
      expect(bridge.sdk, saved == null ? '' : 'sdkRef');
      expect(keys.toSet().length, 1);
      expect(storage.store.values.join(), isNot(contains('synthetic')));
    });
  }
  for (final failure in [401, 403, 404, 409, 422, 429, 503]) {
    test('Respuesta perdida y GET $failure mantienen UUID tras reinicio',
        () async {
      lost = true;
      code = failure;
      // V3.3.0: 404 con intención completa ofrece REC-01 y 409 deriva a
      // revisión (MOBILE_INTEGRATION_V3.6.3). Ningún caso crea otro intento.
      final expected = switch (failure) {
        404 => PaymentOutcome.resolutionAvailable,
        409 => PaymentOutcome.review,
        _ => null,
      };
      if (expected == null) {
        await expectLater(pay(), throwsA(anything));
      } else {
        expect(await pay(), expected);
      }
      expect((await make(9).journal.listAll()), isEmpty);
      if (expected == null) {
        await expectLater(pay(), throwsA(anything));
      } else {
        expect(await pay(), expected);
      }
      code = 200;
      caps.clear();
      expect(await pay(confirm: false), PaymentOutcome.approved);
      expect(posts.length, 1);
      expect(keys.toSet().length, 1);
      expect(bridge.calls, 1);
    });
  }
  test('Consentimiento y alta incierta recuperada sin segundo POST', () async {
    await expectLater(make().enroll(consent: false), throwsStateError);
    expect(posts, isEmpty);
    lost = true;
    code = 404;
    // 404 con intención completa: ofrecer REC-01, nunca reenviar el alta.
    expect(
      (await make().enroll(consent: true)).outcome,
      EnrollmentOutcome.resolutionAvailable,
    );
    code = 200;
    expect((await make().enroll(consent: true)).card?.id, cardId);
    expect(posts.single.headers['X-Financial-Context'], 'a' * 64);
    expect(posts.single.path, ApiEndpoints.mobileWalletCards);
    expect(recorded, isTrue);
    expect(keys.toSet().length, 1);
    expect(await make().journal.listAll(), isEmpty);
  });
  test(
      'Reintento solo con autorización, consentimiento nuevo, token y UUID nuevos',
      () async {
    recovery.addAll({
      'estado': 'RECHAZADO',
      'estado_intento': 'RECHAZADO',
      'estado_pedido': 'PENDIENTE',
      'estado_reserva': 'ACTIVA',
      'puede_reintentar': true,
    });
    expect(await pay(), PaymentOutcome.retry);
    expect(await pay(), PaymentOutcome.retry);
    expect(posts.length, 1);
    await pay(retry: true);
    expect(posts.length, 2);
    expect(keys.toSet().length, 2);
    expect(bridge.calls, 2);
  });
  test('Fallo de lectura o escritura bloquea ambos POST', () async {
    for (final store in [_ReadFailure(), _MemStorage()..failWrites = true]) {
      storage = store;
      await expectLater(pay(), throwsA(anything));
      await expectLater(make().enroll(consent: true), throwsA(anything));
      expect(posts, isEmpty);
    }
  });
  test('Cuarentena sin reescribir ante corrupción y schema futuro', () async {
    await pay();
    posts.clear();
    final key = storage.store.keys.single;
    final raw = storage.store[key]!;
    for (final invalid in [
      '',
      '[',
      '{}',
      raw.replaceFirst('"schemaVersion":1', '"schemaVersion":2'),
      raw.replaceFirst('native_payment', 'unknown'),
      raw.replaceFirst('revision', 'unknown'),
      raw.replaceFirst(']', ',null]'),
    ]) {
      storage.store[key] = invalid;
      await expectLater(pay(), throwsFormatException);
      expect(storage.store[key], invalid);
      expect(posts, isEmpty);
    }
  });
  test('Doble pulsación y coordinación entre instancias', () async {
    final first = pay();
    await expectLater(pay(), throwsStateError);
    await first;
    expect(posts.length, 1);
    await Future.wait([
      for (final id in [7, 8])
        make().pay(order: id, amount: '12.00', confirmed: true),
    ]);
    expect((await make().journal.listAll()).length, 3);
  });
  test('Capacidades, cancelación, marca y tipo inválidos bloquean el envío',
      () async {
    for (final key in ['public_key', 'pagos_nativos', 'marcas']) {
      final old = caps.remove(key);
      await expectLater(pay(), throwsA(anything));
      caps[key] = old;
    }
    bridge.brand = 'unknown';
    await expectLater(pay(), throwsA(anything));
    bridge.brand = 'visa';
    bridge.type = '';
    await expectLater(pay(), throwsA(anything));
    bridge.cancel = true;
    expect(await pay(), PaymentOutcome.cancelled);
    expect(posts, isEmpty);
  });
  test('Sesión perdida mientras se prepara la operación', () async {
    final result = pay();
    active = false;
    await expectLater(result, throwsStateError);
    expect(posts, isEmpty);
  });
}
