// DulceGestión Mobile V3.3.0 — Contrato de pagos seguros con Backend V3.6.5
// (sin cambios de contrato hasta 4b17c3e). Datos 100 % sintéticos.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/network/api_endpoints.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_coordinator.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/data/repositories/native_payment_repository.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/three_ds_challenge.dart';
import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

final _ctx = 'a' * 64;
final _otherCtx = 'b' * 64;
const _cardId = '10000000-0000-4000-8000-000000000005';
const _card = {
  'id': _cardId,
  'tarjeta_sdk': 'sdkRef',
  'estado': 'ACTIVA',
  'marca': 'master',
  'mes': 12,
  'anio': 2099,
  'ultimos_cuatro': '1234',
  'predeterminada': false,
};
const _approved = {
  'pago_id': 9,
  'estado': 'APROBADO',
  'estado_pedido': 'CONFIRMADO',
  'estado_reserva': 'APLICADA',
  'accion': 'FINALIZAR',
  'importe': '610.00',
  'moneda': 'MXN',
  'puede_reintentar': false,
  'operacion_incierta': false,
  'estado_intento': 'APROBADO',
  'registro_tarjeta': 'OPERACION_INDEPENDIENTE',
};
const _challenge = {
  'pago_id': 9,
  'estado': 'PENDIENTE',
  'estado_pedido': 'PENDIENTE',
  'estado_reserva': 'ACTIVA',
  'accion': 'REVISION',
  'importe': '610.00',
  'moneda': 'MXN',
  'puede_reintentar': false,
  'operacion_incierta': false,
  'estado_intento': 'CHALLENGE_PENDIENTE',
  'registro_tarjeta': 'OPERACION_INDEPENDIENTE',
};

const _challengeHtml =
    '<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">'
    '<iframe title="Autenticación bancaria" width="100%" height="600" '
    'referrerpolicy="no-referrer" src="https://www.mercadopago.com.mx/auth/card/validation/pages/remedies/syntheticRemedy01?display_mode=self_hosted&amp;guest_token=synthetic"></iframe>';

Map<String, List<String>> _challengeHeaders(DateTime expires) => {
      'content-type': ['text/html; charset=utf-8'],
      'cache-control': ['private, no-store'],
      'referrer-policy': ['no-referrer'],
      'x-content-type-options': ['nosniff'],
      'x-3ds-expires-at': [expires.toUtc().toIso8601String()],
      'content-security-policy': [
        "default-src 'none'; frame-src https://www.mercadopago.com.mx; "
            "frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
      ],
    };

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

class _Bridge extends NativePaymentBridge {
  int captures = 0;
  bool unavailable = false;
  bool userCancels = false;
  int presented = 0;
  bool threeDs = false;
  ThreeDsViewOutcome view = ThreeDsViewOutcome.closed;
  ThreeDsChallengePage? lastPage;

  @override
  Future<Map<String, dynamic>> getNativeCapabilities() async =>
      {'threeDsSupported': threeDs};

  @override
  Future<Map<String, String>?> launchSecureCardCapture({
    required String publicKey,
    required String mode,
    String amountLabel = '',
    String sdkCardId = '',
    String lastFour = '',
    bool offerSave = false,
  }) async {
    captures++;
    if (unavailable) throw const CardCaptureUnavailableException();
    if (userCancels) return null;
    return {
      'token': 'syntheticFixtureToken$captures',
      'brand': 'master',
      'type': 'debit_card',
      'mode': mode,
    };
  }

  @override
  Future<ThreeDsViewOutcome> presentThreeDsChallenge(
    ThreeDsChallengePage page,
  ) async {
    presented++;
    lastPage = page;
    return view;
  }
}

/// Backend sintético con estado mínimo y registro de cada petición.
class _Server {
  final requests = <RequestOptions>[];
  Map<String, dynamic> caps = {
    'pagos_nativos': true,
    'tarjetas_guardadas': true,
    'checkout_pro': false,
    'marcas': ['visa', 'master'],
    'public_key': 'synthetic',
    'autenticacion_adicional': 'NO_DISPONIBLE',
  };
  String context = _ctx;
  bool losePost = false;
  int recoveryStatus = 200;
  Map<String, dynamic> recovery = {..._approved};
  int enrollmentRecoveryStatus = 200;
  Map<String, dynamic> enrollmentRecovery = {
    'accion': 'FINALIZAR',
    'estado': 'CONFIRMADA',
    'tarjeta': _card,
  };
  int resolutionStatus = 200;
  Map<String, dynamic> Function(RequestOptions o)? resolution;
  int threeDsStatus = 200;
  Map<String, List<String>>? threeDsHeaders;
  String threeDsBody = _challengeHtml;

  Iterable<RequestOptions> get posts =>
      requests.where((r) => r.method == 'POST');
  Iterable<RequestOptions> postsTo(String suffix) =>
      posts.where((r) => r.path.endsWith(suffix));

  ResponseBody _json(Object data, [int status = 200]) =>
      ResponseBody.fromString(
        jsonEncode(data),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  Future<ResponseBody> handle(RequestOptions o) async {
    requests.add(o);
    final path = o.path;
    if (path.endsWith('/contexto')) return _json({'contexto': context});
    if (path.endsWith('/capacidades')) return _json(caps);
    if (path.endsWith('/3ds')) {
      if (threeDsStatus != 200) {
        return _json({'detail': 'x'}, threeDsStatus);
      }
      return ResponseBody.fromBytes(
        utf8.encode(threeDsBody),
        200,
        headers: threeDsHeaders ??
            _challengeHeaders(DateTime.now().add(const Duration(minutes: 30))),
      );
    }
    if (path.endsWith('/resolucion')) {
      if (resolutionStatus != 200) {
        return _json({'detail': 'x'}, resolutionStatus);
      }
      return _json(resolution!(o));
    }
    if (o.method == 'POST') {
      if (losePost) {
        throw DioException(
          requestOptions: o,
          type: DioExceptionType.receiveTimeout,
        );
      }
      return _json(path.endsWith('tarjetas') ? _card : _approved);
    }
    if (path.endsWith('recuperacion')) {
      return path.contains('cartera')
          ? _json(enrollmentRecovery, enrollmentRecoveryStatus)
          : _json(recovery, recoveryStatus);
    }
    return _json([_card]);
  }
}

void main() {
  late _MemStorage storage;
  late _Bridge bridge;
  late _Server server;
  var generation = 1;
  var env = 'staging';

  setUp(() {
    storage = _MemStorage();
    bridge = _Bridge();
    server = _Server();
    generation = 1;
    env = 'staging';
  });

  FinancialRecoveryJournal journalFor([int account = 8]) =>
      FinancialRecoveryJournal(
        storage,
        account,
        environmentOverride: env,
        apiBaseUrlOverride: env == 'production'
            ? AppConfig.productionApiUrl
            : AppConfig.stagingApiUrl,
      );

  FinancialCoordinator make([int account = 8]) {
    final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'));
    dio.httpClientAdapter = _StubAdapter(server.handle);
    return FinancialCoordinator(
      journalFor(account),
      ApiPaymentGatewayAdapter(dio, generation: () => generation),
      bridge,
      () => true,
    );
  }

  Future<PaymentOutcome> pay({
    bool confirm = true,
    bool consent = false,
    String amount = '610.00',
  }) =>
      make().pay(
        order: 45,
        amount: amount,
        confirmed: confirm,
        consent: consent,
      );

  Map<String, dynamic> closedPayment(RequestOptions o) => {
        'contexto': _ctx,
        'clave': o.headers['Idempotency-Key'],
        'pedido_id': 45,
        'estado': 'CERRADA_SIN_ENVIO',
        'accion': 'SOLICITAR_CONSENTIMIENTO',
        'puede_reintentar': true,
        'importe': '610.00',
        'moneda': 'MXN',
      };

  Map<String, dynamic> closedEnrollment(RequestOptions o) => {
        'contexto': _ctx,
        'clave': o.headers['Idempotency-Key'],
        'pedido_id': null,
        'estado': 'CERRADA_SIN_ENVIO',
        'accion': 'SOLICITAR_CONSENTIMIENTO',
        'puede_reintentar': true,
        'importe': null,
        'moneda': null,
      };

  /// Deja una intención de pago persistida cuya respuesta se perdió.
  Future<String> lostPayment() async {
    server.losePost = true;
    server.recoveryStatus = 404;
    expect(await pay(), PaymentOutcome.resolutionAvailable);
    server.losePost = false;
    final entry = await journalFor().findPendingForOrder(45);
    expect(entry, isNotNull);
    return entry!.idempotencyKey;
  }

  group('Contexto financiero en altas de tarjeta', () {
    test('El alta envía X-Financial-Context y lo persiste antes del POST',
        () async {
      String? persisted;
      final original = server.handle;
      final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'));
      dio.httpClientAdapter = _StubAdapter((o) async {
        if (o.method == 'POST' && o.path.endsWith('tarjetas')) {
          persisted = (await journalFor().listAll()).single.financialContext;
        }
        return original(o);
      });
      final coordinator = FinancialCoordinator(
        journalFor(),
        ApiPaymentGatewayAdapter(dio, generation: () => generation),
        bridge,
        () => true,
      );
      final result = await coordinator.enroll(consent: true);
      expect(result.outcome, EnrollmentOutcome.saved);
      final post = server.postsTo('tarjetas').single;
      expect(post.path, ApiEndpoints.mobileWalletCards);
      expect(post.headers['X-Financial-Context'], _ctx);
      expect(post.extra['financialGeneration'], 1);
      expect(persisted, _ctx);
      expect(await journalFor().listAll(), isEmpty);
    });

    for (final invalid in ['', 'A' * 64, 'a' * 63, 'g' * 64]) {
      test('Contexto inválido "$invalid" impide capturar y enviar', () async {
        server.context = invalid;
        await expectLater(
          make().enroll(consent: true),
          throwsA(isA<FormatException>()),
        );
        expect(bridge.captures, 0);
        expect(server.posts, isEmpty);
      });
    }

    test('Contexto expirado (409 en el POST) no reenvía: deja REC-01',
        () async {
      // Un 409 del servidor llega antes de crear el alta: la recuperación
      // responde 404 y solo se ofrece resolución.
      server.losePost = true;
      server.enrollmentRecoveryStatus = 404;
      final result = await make().enroll(consent: true);
      expect(result.outcome, EnrollmentOutcome.resolutionAvailable);
      expect(server.postsTo('tarjetas').length, 1);
      final entry = (await journalFor().listAll()).single;
      expect(entry.status, RecoveryEntryStatus.uncertain);
      expect(entry.financialContext, _ctx);
    });

    test('SIN_ENVIO_TARJETA finaliza sin tarjeta y sin reenviar', () async {
      server.losePost = true;
      server.enrollmentRecovery = {
        'accion': 'FINALIZAR',
        'estado': 'SIN_ENVIO_TARJETA',
        'tarjeta': null,
      };
      final result = await make().enroll(consent: true);
      expect(result.outcome, EnrollmentOutcome.notSent);
      expect(result.card, isNull);
      expect(server.postsTo('tarjetas').length, 1);
      expect(server.postsTo('resolucion'), isEmpty);
      expect(await journalFor().listAll(), isEmpty);
    });

    test('ELIMINADA finaliza sin tarjeta y sin registrar de nuevo', () async {
      server.losePost = true;
      server.enrollmentRecovery = {
        'accion': 'FINALIZAR',
        'estado': 'ELIMINADA',
        'tarjeta': null,
      };
      expect(
        (await make().enroll(consent: true)).outcome,
        EnrollmentOutcome.deleted,
      );
      expect(server.postsTo('tarjetas').length, 1);
    });

    test('INCIERTA mantiene la intención en revisión', () async {
      server.losePost = true;
      server.enrollmentRecovery = {
        'accion': 'REVISION',
        'estado': 'INCIERTA',
        'tarjeta': null,
      };
      await expectLater(make().enroll(consent: true), throwsStateError);
      expect((await journalFor().listAll()).single.idempotencyKey, isNotEmpty);
    });

    test('REC-01 de alta: verificación, consentimiento y UUID nuevo', () async {
      server.losePost = true;
      server.enrollmentRecoveryStatus = 404;
      await make().enroll(consent: true);
      final original = (await journalFor().listAll()).single.idempotencyKey;
      server.losePost = false;
      server.resolution = closedEnrollment;
      expect(
        (await make().resolveEnrollment()).outcome,
        EnrollmentOutcome.consentRequired,
      );
      final resolution = server.postsTo('tarjetas/resolucion').single;
      expect(resolution.headers['Idempotency-Key'], original);
      expect(resolution.headers['X-Financial-Context'], _ctx);
      expect(resolution.data, isNull);
      // Sin consentimiento explícito de reemplazo, solo vuelve a consultar.
      expect(
        (await make().enroll(consent: true)).outcome,
        EnrollmentOutcome.resolutionAvailable,
      );
      expect(server.postsTo('/tarjetas').length, 1);
      final result = await make().enroll(consent: true, replaceClosed: true);
      expect(result.outcome, EnrollmentOutcome.saved);
      final creations = server.postsTo('/tarjetas').toList();
      expect(creations.length, 2);
      expect(creations.last.headers['Idempotency-Key'], isNot(original));
      expect(bridge.captures, 2);
    });

    test('Resolución de alta con campos comerciales no nulos se rechaza',
        () async {
      server.losePost = true;
      server.enrollmentRecoveryStatus = 404;
      await make().enroll(consent: true);
      server.resolution = (o) => {...closedEnrollment(o), 'pedido_id': 45};
      await expectLater(make().resolveEnrollment(), throwsStateError);
      await expectLater(
        make().enroll(consent: true, replaceClosed: true),
        throwsStateError,
      );
      expect(server.postsTo('/tarjetas').length, 1);
    });
  });

  group('REC-01 en pagos nativos', () {
    test('404 ofrece resolución y no crea un segundo intento', () async {
      final key = await lostPayment();
      expect(await pay(), PaymentOutcome.resolutionAvailable);
      expect(server.postsTo('pagos-nativos').length, 1);
      expect(
        (await journalFor().findPendingForOrder(45))!.idempotencyKey,
        key,
      );
    });

    test('Resolución cotejada solicita consentimiento sin crear pagos',
        () async {
      final key = await lostPayment();
      server.resolution = closedPayment;
      expect(
        await make().resolve(order: 45, amount: '610.00'),
        PaymentOutcome.consentRequired,
      );
      final r = server.postsTo('resolucion').single;
      expect(r.path, ApiEndpoints.mobileNativePaymentResolution(45));
      expect(r.headers['Idempotency-Key'], key);
      expect(r.headers['X-Financial-Context'], _ctx);
      expect(r.extra['financialGeneration'], 1);
      expect(server.postsTo('pagos-nativos').length, 1);
    });

    test('Consentimiento explícito reemplaza el UUID una sola vez', () async {
      final key = await lostPayment();
      server.resolution = closedPayment;
      server.recoveryStatus = 404;
      expect(await pay(consent: false), PaymentOutcome.resolutionAvailable);
      expect(server.postsTo('pagos-nativos').length, 1);
      server.recoveryStatus = 200;
      // La recuperación con el UUID nuevo encuentra el pago aprobado.
      var first = true;
      final original = server.handle;
      final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'));
      dio.httpClientAdapter = _StubAdapter((o) async {
        if (o.path.endsWith('pagos-nativos/recuperacion') && first) {
          first = false;
          server.requests.add(o);
          return ResponseBody.fromString(
            jsonEncode({'detail': 'x'}),
            404,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        return original(o);
      });
      final coordinator = FinancialCoordinator(
        journalFor(),
        ApiPaymentGatewayAdapter(dio),
        bridge,
        () => true,
      );
      final outcome = await coordinator.pay(
        order: 45,
        amount: '610.00',
        confirmed: true,
        consent: true,
      );
      expect(outcome, PaymentOutcome.approved);
      final creations = server.postsTo('/pagos-nativos').toList();
      expect(creations.length, 2);
      final newKey = creations.last.headers['Idempotency-Key'] as String;
      expect(newKey, isNot(key));
      expect(FinancialRecoveryJournal.validId(newKey), isTrue);
      final entry = (await journalFor().findPendingForOrder(45))!;
      expect(entry.idempotencyKey, newKey);
      expect(entry.previousIdempotencyKey, key);
      expect(entry.financialContext, _ctx);
      expect(server.postsTo('resolucion').length, 1);
    });

    for (final field in ['clave', 'contexto', 'pedido_id', 'importe']) {
      test('Resolución con $field distinto no habilita consentimiento',
          () async {
        await lostPayment();
        server.resolution = (o) => {
              ...closedPayment(o),
              field: switch (field) {
                'clave' => '186f2444-caf3-49b6-b303-daa973da965a',
                'contexto' => _otherCtx,
                'pedido_id' => 46,
                _ => '611.00',
              },
            };
        expect(
          await make().resolve(order: 45, amount: '610.00'),
          PaymentOutcome.review,
        );
        expect(await pay(consent: true), PaymentOutcome.review);
        expect(server.postsTo('/pagos-nativos').length, 1);
      });
    }

    for (final missing in ['estado', 'accion', 'puede_reintentar', 'moneda']) {
      test('Resolución sin $missing nunca se interpreta como cierre', () async {
        await lostPayment();
        server.resolution = (o) => {...closedPayment(o)}..remove(missing);
        expect(
          await make().resolve(order: 45, amount: '610.00'),
          PaymentOutcome.review,
        );
      });
    }

    for (final status in [409, 403, 422]) {
      test('Resolución HTTP $status deriva a revisión', () async {
        await lostPayment();
        server.resolutionStatus = status;
        expect(
          await make().resolve(order: 45, amount: '610.00'),
          PaymentOutcome.review,
        );
      });
    }

    for (final status in [429, 503, 500]) {
      test('Resolución HTTP $status permite repetir solo la resolución',
          () async {
        final key = await lostPayment();
        server.resolutionStatus = status;
        expect(
          await make().resolve(order: 45, amount: '610.00'),
          PaymentOutcome.resolutionAvailable,
        );
        expect(
          (await journalFor().findPendingForOrder(45))!.idempotencyKey,
          key,
        );
        expect(server.postsTo('/pagos-nativos').length, 1);
      });
    }

    test('Cambio de contexto antes del reemplazo aísla la intención', () async {
      await lostPayment();
      server.resolution = closedPayment;
      server.context = _otherCtx;
      expect(await pay(consent: true), PaymentOutcome.review);
      expect(bridge.captures, 1);
      expect(server.postsTo('/pagos-nativos').length, 1);
    });

    test('Referencia 3.2.3 sin contexto con 404 queda aislada', () async {
      final legacy = FinancialRecoveryEntry(
        idempotencyKey: '186f2444-caf3-49b6-b303-daa973da965a',
        operationType: FinancialOperationType.nativePayment,
        accountId: 8,
        environment: 'staging',
        apiBaseUrl: AppConfig.stagingApiUrl,
        createdAt: DateTime.utc(2026, 12, 10),
        orderId: 45,
      );
      await journalFor().recordBeforePost(legacy);
      server.recoveryStatus = 404;
      expect(await pay(consent: true), PaymentOutcome.review);
      expect(server.postsTo('resolucion'), isEmpty);
      expect(server.posts, isEmpty);
    });

    test('409 en recuperación deriva a revisión sin crear intentos', () async {
      server.losePost = true;
      server.recoveryStatus = 409;
      expect(await pay(), PaymentOutcome.review);
      server.losePost = false;
      expect(await pay(), PaymentOutcome.review);
      expect(server.postsTo('/pagos-nativos').length, 1);
    });

    test('Operaciones concurrentes sobre el mismo pedido se rechazan',
        () async {
      final first = pay();
      await expectLater(pay(), throwsStateError);
      expect(await first, PaymentOutcome.approved);
      expect(server.postsTo('/pagos-nativos').length, 1);
    });
  });

  group('Journal REC-01', () {
    Future<FinancialRecoveryEntry> seed() async {
      final entry = FinancialRecoveryEntry(
        idempotencyKey: '186f2444-caf3-49b6-b303-daa973da965a',
        operationType: FinancialOperationType.nativePayment,
        accountId: 8,
        environment: 'staging',
        apiBaseUrl: AppConfig.stagingApiUrl,
        createdAt: DateTime.utc(2026, 12, 15),
        orderId: 45,
        financialContext: _ctx,
      );
      await journalFor().recordBeforePost(entry);
      return entry;
    }

    test('Rechaza UUID no v4, contexto distinto y clave duplicada', () async {
      final entry = await seed();
      final journal = journalFor();
      await expectLater(
        journal.replaceAtomicallyAfterConsent(
          previousIdempotencyKey: entry.idempotencyKey,
          newIdempotencyKey: 'not-a-uuid',
          financialContext: _ctx,
          explicitUserConsent: true,
        ),
        throwsArgumentError,
      );
      await expectLater(
        journal.replaceAtomicallyAfterConsent(
          previousIdempotencyKey: entry.idempotencyKey,
          newIdempotencyKey: '228eda99-f9d5-4162-9fce-ff099fab5a8b',
          financialContext: _otherCtx,
          explicitUserConsent: true,
        ),
        throwsStateError,
      );
      await expectLater(
        journal.replaceAtomicallyAfterConsent(
          previousIdempotencyKey: entry.idempotencyKey,
          newIdempotencyKey: '228eda99-f9d5-4162-9fce-ff099fab5a8b',
          financialContext: _ctx,
          explicitUserConsent: false,
        ),
        throwsStateError,
      );
      expect(
        (await journal.listAll()).single.idempotencyKey,
        entry.idempotencyKey,
      );
    });

    test('Entradas 3.2.x previas se leen sin migración', () async {
      final entry = await seed();
      final raw = storage.store.values.single;
      final decoded = jsonDecode(raw) as List;
      expect((decoded.single as Map)['schemaVersion'], 1);
      expect(
        (await journalFor().listAll()).single.idempotencyKey,
        entry.idempotencyKey,
      );
    });

    test('El journal nunca persiste tokens ni HTML de desafío', () async {
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      bridge.threeDs = true;
      server.recovery = {..._challenge};
      expect(await pay(), PaymentOutcome.challengePending);
      await make().authenticate(order: 45, amount: '610.00');
      final stored = storage.store.values.join();
      expect(stored, isNot(contains('synthetic')));
      expect(stored, isNot(contains('iframe')));
      expect(stored, isNot(contains('mercadopago')));
    });
  });

  group('Desafío 3DS (CHALLENGE_PENDIENTE)', () {
    test('CHALLENGE_PENDIENTE no permite un segundo cobro', () async {
      server.recovery = {..._challenge};
      expect(await pay(), PaymentOutcome.challengePending);
      expect(await pay(), PaymentOutcome.challengePending);
      expect(await pay(confirm: false), PaymentOutcome.challengePending);
      expect(server.postsTo('/pagos-nativos').length, 1);
      expect(bridge.captures, 1);
    });

    test('Con NO_DISPONIBLE no se solicita ni presenta el desafío', () async {
      server.recovery = {..._challenge};
      await pay();
      expect(await make().canPresentChallenge(45), isFalse);
      final attempt = await make().authenticate(order: 45, amount: '610.00');
      expect(attempt.outcome, PaymentOutcome.challengePending);
      expect(attempt.rejection, ThreeDsRejection.unavailable);
      expect(server.postsTo('/3ds'), isEmpty);
      expect(bridge.presented, 0);
    });

    test('3DS_2_0 sin vista segura bloquea la captura antes del POST',
        () async {
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      await expectLater(pay(), throwsStateError);
      expect(bridge.captures, 0);
      expect(server.posts, isEmpty);
    });

    test('Valor de autenticación fuera del contrato bloquea el pago', () async {
      server.caps['autenticacion_adicional'] = '3DS_3_0';
      bridge.threeDs = true;
      await expectLater(pay(), throwsStateError);
      expect(server.posts, isEmpty);
    });

    test('200 verificado: UUID original, sin cuerpo y consulta posterior',
        () async {
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      bridge.threeDs = true;
      server.recovery = {..._challenge};
      expect(await pay(), PaymentOutcome.challengePending);
      final key = (await journalFor().findPendingForOrder(45))!.idempotencyKey;
      expect(await make().canPresentChallenge(45), isTrue);
      final before = server.requests.length;
      final attempt = await make().authenticate(order: 45, amount: '610.00');
      final request = server.postsTo('/3ds').single;
      expect(request.path, ApiEndpoints.mobileNativePaymentThreeDs(45, 9));
      expect(request.headers['Idempotency-Key'], key);
      expect(request.data, isNull);
      expect(request.followRedirects, isFalse);
      expect(request.extra['financialGeneration'], 1);
      expect(bridge.presented, 1);
      expect(
        bridge.lastPage!.protectionHeaders.keys,
        isNot(contains('authorization')),
      );
      // Después de la vista siempre se consulta con la clave original.
      final after = server.requests.skip(before).toList();
      expect(
        after.last.path,
        ApiEndpoints.mobileNativePaymentRecovery(45),
      );
      expect(after.last.headers['Idempotency-Key'], key);
      expect(attempt.outcome, PaymentOutcome.challengePending);
      expect(attempt.view, ThreeDsViewOutcome.closed);
      expect(server.postsTo('/pagos-nativos').length, 1);
    });

    test('Cerrar la vista con pago aprobado se confirma solo por consulta',
        () async {
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      bridge.threeDs = true;
      server.recovery = {..._challenge};
      await pay();
      final original = server.handle;
      final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'));
      var approvedNow = false;
      dio.httpClientAdapter = _StubAdapter((o) async {
        if (o.path.endsWith('/3ds')) approvedNow = true;
        if (approvedNow && o.path.endsWith('recuperacion')) {
          server.recovery = {..._approved};
        }
        return original(o);
      });
      final coordinator = FinancialCoordinator(
        journalFor(),
        ApiPaymentGatewayAdapter(dio, generation: () => generation),
        bridge,
        () => true,
      );
      final attempt =
          await coordinator.authenticate(order: 45, amount: '610.00');
      expect(attempt.outcome, PaymentOutcome.approved);
    });

    test('204 no presenta vista y vuelve a consultar', () async {
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      bridge.threeDs = true;
      server.recovery = {..._challenge};
      await pay();
      server.threeDsStatus = 204;
      final attempt = await make().authenticate(order: 45, amount: '610.00');
      expect(bridge.presented, 0);
      expect(attempt.outcome, PaymentOutcome.challengePending);
    });

    for (final entry in {
      409: ThreeDsRejection.conflict,
      503: ThreeDsRejection.unavailable,
      429: ThreeDsRejection.rateLimited,
      403: ThreeDsRejection.forbidden,
      500: ThreeDsRejection.unverifiable,
    }.entries) {
      test('HTTP ${entry.key} se clasifica sin renderizar', () async {
        server.caps['autenticacion_adicional'] = '3DS_2_0';
        bridge.threeDs = true;
        server.recovery = {..._challenge};
        await pay();
        server.threeDsStatus = entry.key;
        final attempt = await make().authenticate(order: 45, amount: '610.00');
        expect(attempt.rejection, entry.value);
        expect(bridge.presented, 0);
        expect(attempt.outcome, PaymentOutcome.challengePending);
        expect(await journalFor().findPendingForOrder(45), isNotNull);
      });
    }

    test('Reserva no ACTIVA impide solicitar el desafío', () async {
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      bridge.threeDs = true;
      server.recovery = {..._challenge, 'estado_reserva': 'VENCIDA'};
      await pay();
      await make().authenticate(order: 45, amount: '610.00');
      expect(server.postsTo('/3ds'), isEmpty);
      expect(bridge.presented, 0);
    });

    test('Vencimiento de la vista solo provoca una consulta', () async {
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      bridge.threeDs = true;
      bridge.view = ThreeDsViewOutcome.expired;
      server.recovery = {..._challenge};
      await pay();
      final attempt = await make().authenticate(order: 45, amount: '610.00');
      expect(attempt.view, ThreeDsViewOutcome.expired);
      expect(attempt.outcome, PaymentOutcome.challengePending);
      expect(server.postsTo('/pagos-nativos').length, 1);
    });

    test('Production nunca presenta el desafío', () async {
      final journal = FinancialRecoveryJournal(
        storage,
        8,
        environmentOverride: 'production',
        apiBaseUrlOverride: AppConfig.productionApiUrl,
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid'));
      dio.httpClientAdapter = _StubAdapter(server.handle);
      server.caps['autenticacion_adicional'] = '3DS_2_0';
      bridge.threeDs = true;
      final coordinator = FinancialCoordinator(
        journal,
        ApiPaymentGatewayAdapter(dio),
        bridge,
        () => true,
      );
      expect(await coordinator.canPresentChallenge(45), isFalse);
      await expectLater(
        coordinator.pay(order: 45, amount: '610.00', confirmed: true),
        throwsStateError,
      );
      expect(server.posts, isEmpty);
    });
  });

  group('Clasificación estricta del POST 3ds', () {
    final now = DateTime.utc(2026, 12, 17, 12);
    final later = now.add(const Duration(minutes: 30));
    ThreeDsChallengeResult classify({
      int status = 200,
      Map<String, List<String>>? headers,
      String body = _challengeHtml,
    }) =>
        ThreeDsChallengePage.classify(
          statusCode: status,
          headers: headers ?? _challengeHeaders(later),
          body: utf8.encode(body),
          now: now,
        );

    test('200 con todas las protecciones es presentable', () {
      final result = classify();
      expect(result, isA<ThreeDsChallengePage>());
      final page = result as ThreeDsChallengePage;
      expect(page.expiresAt, later);
      expect(
        page.protectionHeaders.keys.toSet(),
        {
          'cache-control',
          'content-security-policy',
          'referrer-policy',
          'x-content-type-options',
          'x-3ds-expires-at',
        },
      );
    });

    test('204 exige releer el pago sin decodificar', () {
      expect(classify(status: 204, body: ''), isA<ThreeDsChallengeRefresh>());
    });

    for (final status in [401, 403, 404, 409, 422, 429, 500, 503, 302, 418]) {
      test('HTTP $status nunca se renderiza', () {
        expect(classify(status: status), isA<ThreeDsChallengeRejected>());
      });
    }

    Map<String, List<String>> without(String name) =>
        {..._challengeHeaders(later)}..remove(name);
    Map<String, List<String>> replace(String name, List<String> value) =>
        {..._challengeHeaders(later), name: value};

    final invalidHeaders = <String, Map<String, List<String>> Function()>{
      'sin content-type': () => without('content-type'),
      'JSON en 200': () => replace('content-type', ['application/json']),
      'charset distinto': () =>
          replace('content-type', ['text/html; charset=iso-8859-1']),
      'sin no-store': () => replace('cache-control', ['private']),
      'sin CSP': () => without('content-security-policy'),
      'frame-src de otro país': () => replace('content-security-policy', [
            "default-src 'none'; frame-src https://www.mercadopago.com.ar; "
                "frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
          ]),
      'frame-src comodín': () => replace('content-security-policy', [
            "default-src 'none'; frame-src https:; "
                "frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
          ]),
      'CSP sin form-action': () => replace('content-security-policy', [
            "default-src 'none'; frame-src https://www.mercadopago.com.mx; "
                "frame-ancestors 'none'; base-uri 'none'",
          ]),
      'CSP duplicada': () => replace('content-security-policy', [
            "default-src 'none'",
            "default-src 'none'",
          ]),
      'referrer distinto': () => replace('referrer-policy', ['origin']),
      'sin nosniff': () => without('x-content-type-options'),
    };
    for (final entry in invalidHeaders.entries) {
      test('Rechaza respuesta ${entry.key}', () {
        expect(
          classify(headers: entry.value()),
          isA<ThreeDsChallengeRejected>(),
        );
      });
    }

    test('Vigencia vencida, ausente o sin zona horaria se rechaza', () {
      for (final value in [
        now.subtract(const Duration(seconds: 1)).toIso8601String(),
        '2026-12-17T12:30:00',
      ]) {
        final result = classify(headers: replace('x-3ds-expires-at', [value]));
        expect(
          (result as ThreeDsChallengeRejected).reason,
          ThreeDsRejection.expired,
        );
      }
      expect(
        (classify(headers: without('x-3ds-expires-at'))
                as ThreeDsChallengeRejected)
            .reason,
        ThreeDsRejection.expired,
      );
    });

    test('Cuerpo con script, otro origen, sin iframe o excesivo se rechaza',
        () {
      for (final body in [
        '$_challengeHtml<script>alert(1)</script>',
        _challengeHtml.replaceAll('mercadopago.com.mx', 'evil.example'),
        _challengeHtml.replaceAll('https://', 'http://'),
        '<!doctype html><p>sin iframe</p>',
        '$_challengeHtml$_challengeHtml',
        'x' * (ThreeDsChallengePage.maxBodyBytes + 1),
      ]) {
        expect(classify(body: body), isA<ThreeDsChallengeRejected>());
      }
    });

    test('UTF-8 inválido se rechaza', () {
      final result = ThreeDsChallengePage.classify(
        statusCode: 200,
        headers: _challengeHeaders(later),
        body: [0xC3, 0x28],
        now: now,
      );
      expect(result, isA<ThreeDsChallengeRejected>());
    });
  });

  group('Modelos frente a OpenAPI 3.6.5', () {
    test('PaymentCapabilities reconoce solo literales del contrato', () {
      NativePaymentCapabilities parse(String value) =>
          NativePaymentCapabilities.fromJson({
            ...{
              'pagos_nativos': true,
              'tarjetas_guardadas': true,
              'checkout_pro': true,
              'marcas': ['visa'],
              'public_key': 'synthetic',
            },
            'autenticacion_adicional': value,
          });
      expect(parse('NO_DISPONIBLE').isThreeDsChallengeEnabled, isFalse);
      expect(parse('NO_DISPONIBLE').hasKnownAdditionalAuthentication, isTrue);
      expect(parse('3DS_2_0').isThreeDsChallengeEnabled, isTrue);
      expect(parse('3ds_2_0').isThreeDsChallengeEnabled, isFalse);
      expect(parse('3ds_2_0').hasKnownAdditionalAuthentication, isFalse);
    });

    test('RecoveredPayment CHALLENGE_PENDIENTE exige campos coherentes', () {
      expect(
        NativePaymentRecoveryResponse.fromJson(_challenge).isChallengePending,
        isTrue,
      );
      for (final change in <String, Object?>{
        'operacion_incierta': true,
        'accion': 'FINALIZAR',
        'puede_reintentar': true,
        'estado': 'APROBADO',
        'pago_id': null,
        'estado_intento': 'CONCILIACION',
      }.entries) {
        final json = {..._challenge, change.key: change.value};
        expect(
          NativePaymentRecoveryResponse.fromJson(json).isChallengePending,
          isFalse,
          reason: change.key,
        );
        expect(
          NativePaymentRecoveryResponse.fromJson(json).isCommerciallyConfirmed,
          isFalse,
        );
      }
    });

    test('EnrollmentRecovery SIN_ENVIO_TARJETA nunca equivale a confirmada',
        () {
      final r = CardEnrollmentRecoveryResponse.fromJson({
        'accion': 'FINALIZAR',
        'estado': 'SIN_ENVIO_TARJETA',
        'tarjeta': null,
      });
      expect(r.isNotSent, isTrue);
      expect(r.isConfirmed, isFalse);
      expect(
        CardEnrollmentRecoveryResponse.fromJson({
          'accion': 'REVISION',
          'estado': 'SIN_ENVIO_TARJETA',
          'tarjeta': null,
        }).isNotSent,
        isFalse,
      );
    });

    test('Resolution sin campos no se interpreta como cierre', () {
      final empty = FinancialResolutionResponse.fromJson(const {});
      expect(empty.isClosedWithoutDispatch, isFalse);
      expect(empty.requiresExplicitConsent, isFalse);
      expect(
        empty.matchesEnrollment(idempotencyKey: '', financialContext: ''),
        isFalse,
      );
    });

    test('SavedCard estado y campos del esquema', () {
      final card = SavedCard.fromJson(_card);
      expect(card.id, _cardId);
      expect(card.sdkCardId, 'sdkRef');
      expect(card.brand, CardBrand.mastercard);
      expect(card.status, SavedCardStatus.activa);
    });
  });

  group('Formulario de tarjeta nueva antes de cualquier cobro', () {
    test('La captura se abre una vez y antes del único POST de pago', () async {
      expect(await pay(), PaymentOutcome.approved);
      expect(bridge.captures, 1);
      expect(server.postsTo('/pagos-nativos').length, 1);
    });

    test('Sin confirmación explícita no se abre el formulario ni se cobra',
        () async {
      expect(await pay(confirm: false), PaymentOutcome.ready);
      expect(bridge.captures, 0);
      expect(server.postsTo('/pagos-nativos'), isEmpty);
    });

    test('Cancelación voluntaria: sin cobro ni intento registrado', () async {
      bridge.userCancels = true;
      expect(await pay(), PaymentOutcome.cancelled);
      expect(server.postsTo('/pagos-nativos'), isEmpty);
      expect(await journalFor().findPendingForOrder(45), isNull);
    });

    test('Formulario que no abre: error propio, sin cobro ni intento',
        () async {
      bridge.unavailable = true;
      await expectLater(
        pay(),
        throwsA(isA<CardCaptureUnavailableException>()),
      );
      expect(server.postsTo('/pagos-nativos'), isEmpty);
      expect(await journalFor().findPendingForOrder(45), isNull);
      // Al reintentar con el formulario disponible se sigue el flujo normal.
      bridge.unavailable = false;
      bridge.userCancels = true;
      expect(await pay(), PaymentOutcome.cancelled);
      expect(bridge.captures, 2);
    });
  });

  group('Operación anterior cerrada sin cargo (pedido 4, 2026-12-17)', () {
    // Respuesta exacta registrada en el dispositivo físico.
    Map<String, dynamic> rejected({
      String estado = 'RECHAZADO',
      String reserva = 'VENCIDA',
      String accion = 'FINALIZAR',
      bool incierta = false,
      bool reintento = false,
    }) =>
        {
          'pago_id': 4,
          'estado': estado,
          'estado_intento': estado,
          'estado_pedido': 'PENDIENTE',
          'estado_reserva': reserva,
          'accion': accion,
          'moneda': 'MXN',
          'importe': '610.00',
          'puede_reintentar': reintento,
          'operacion_incierta': incierta,
        };

    Future<void> pendingEntry() async {
      await lostPayment();
      server.recoveryStatus = 200;
    }

    test('Rechazado con reserva vencida: se cierra y deja de bloquear',
        () async {
      await pendingEntry();
      server.recovery = rejected();
      expect(await pay(confirm: false), PaymentOutcome.closed);
      expect(await journalFor().findPendingForOrder(45), isNull);
      expect(await journalFor().listAll(), isEmpty);
      expect(
        server.postsTo('/pagos-nativos').length,
        1,
        reason: 'Cerrar nunca envía un cobro',
      );
    });

    test('Cierre sin importe conocido (consulta desde otro flujo)', () async {
      await pendingEntry();
      server.recovery = rejected();
      expect(
        await make().pay(order: 45, amount: null, confirmed: false),
        PaymentOutcome.closed,
      );
      expect(await journalFor().findPendingForOrder(45), isNull);
    });

    for (final estado in ['CANCELADO', 'VENCIDO']) {
      test('$estado final sin reintento también se cierra', () async {
        await pendingEntry();
        server.recovery = rejected(estado: estado);
        expect(await pay(confirm: false), PaymentOutcome.closed);
      });
    }

    test('Resultado incierto conserva la protección', () async {
      await pendingEntry();
      server.recovery = rejected(incierta: true);
      expect(await pay(confirm: false), PaymentOutcome.review);
      expect(await journalFor().findPendingForOrder(45), isNotNull);
    });

    test('Acción REVISION conserva la protección', () async {
      await pendingEntry();
      server.recovery = rejected(accion: 'REVISION');
      expect(await pay(confirm: false), PaymentOutcome.review);
      expect(await journalFor().findPendingForOrder(45), isNotNull);
    });

    test('Pago aún pendiente nunca se cierra', () async {
      await pendingEntry();
      server.recovery = rejected(estado: 'PENDIENTE', accion: 'CONSULTAR');
      expect(await pay(confirm: false), isNot(PaymentOutcome.closed));
      expect(await journalFor().findPendingForOrder(45), isNotNull);
    });

    test('Rechazado con reserva activa sigue ofreciendo reintento', () async {
      await pendingEntry();
      server.recovery = rejected(reserva: 'ACTIVA', reintento: true);
      expect(await pay(confirm: false), PaymentOutcome.retry);
      expect(await journalFor().findPendingForOrder(45), isNotNull);
    });

    test('Otra cuenta no ve ni cierra la operación', () async {
      await pendingEntry();
      server.recovery = rejected();
      expect(await journalFor(9).findPendingForOrder(45), isNull);
      expect(await journalFor().findPendingForOrder(45), isNotNull);
    });
  });

  group('Ambiente de captura Native (staging y demo)', () {
    test('AppConfig.isSandboxEnvironment acepta solo staging y demo', () {
      expect(AppConfig.isSandboxEnvironment('staging'), isTrue);
      expect(AppConfig.isSandboxEnvironment('demo'), isTrue);
      for (final other in ['production', 'development', 'qa', 'Demo', '']) {
        expect(AppConfig.isSandboxEnvironment(other), isFalse, reason: other);
      }
    });

    for (final sandbox in ['staging', 'demo']) {
      test('$sandbox invoca el SDK de captura y envía un único pago', () async {
        env = sandbox;
        expect(await pay(), isNot(PaymentOutcome.cancelled));
        expect(bridge.captures, 1);
        expect(server.postsTo('/pagos-nativos').length, 1);
        expect(
          (await journalFor().findPendingForOrder(45))?.environment ?? sandbox,
          sandbox,
        );
      });

      test('$sandbox permite presentar 3DS cuando el backend lo anuncia',
          () async {
        env = sandbox;
        server.caps['autenticacion_adicional'] = '3DS_2_0';
        bridge.threeDs = true;
        server.recovery = {..._challenge};
        expect(await pay(), PaymentOutcome.challengePending);
        expect(await make().canPresentChallenge(45), isTrue);
      });
    }

    for (final blocked in ['production', 'qa']) {
      test('$blocked nunca invoca el SDK ni envía pagos', () async {
        env = blocked;
        await expectLater(pay(), throwsA(anything));
        expect(bridge.captures, 0);
        expect(server.postsTo('/pagos-nativos'), isEmpty);
        expect(await make().canPresentChallenge(45), isFalse);
      });
    }
  });
}
