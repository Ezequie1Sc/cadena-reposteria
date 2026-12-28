// V3.3.3 — Rechazo definitivo sin cargo y reintento seguro del mismo pedido.
// Evidencia: pedido 9 (OTHE), 2026-12-17: el servidor permitía reintentar y la app lo bloqueaba.
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:dulcegestion_mobile/features/orders/data/repositories/orders_repository.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_coordinator.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/purchase_screen.dart';
import 'package:dulcegestion_mobile/shared/providers/core_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _Storage extends Fake implements SecureStorageService {
  final entries = <String, String>{};
  @override
  Future<String?> readReference(String key) async => entries[key];
  @override
  Future<void> writeReference(String key, String? value) async {
    if (value == null) {
      entries.remove(key);
    } else {
      entries[key] = value;
    }
  }
}

class _Gateway extends Mock implements PaymentGatewayAdapter {}

class _Checkout extends Mock implements CheckoutRepository {}

class _Orders extends Mock implements OrdersRepository {}

class _Bridge extends NativePaymentBridge {
  int captures = 0;
  bool userCancels = false;

  @override
  Future<Map<String, dynamic>> getNativeCapabilities() async =>
      {'threeDsSupported': false};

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
    if (userCancels) return null;
    return {
      'mode': mode,
      'brand': 'master',
      'type': 'credit_card',
      'token': 'tok${'a' * 29}',
    };
  }
}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.authenticated(
        SessionProfile(
          id: 8,
          roleId: 1,
          role: 'CLIENTE',
          firstName: 'Cliente',
          lastName: 'Prueba',
          active: true,
          status: 'ACTIVO',
        ),
      );
}

const _key = '186f2444-caf3-49b6-b303-daa973da965a';
final _ctx = 'a' * 64;

NativePaymentRecoveryResponse _rejected(int payment, {bool retry = true}) =>
    NativePaymentRecoveryResponse(
      attemptStatus: 'RECHAZADO',
      isUncertainOperation: false,
      paymentId: payment,
      status: 'RECHAZADO',
      orderStatus: 'PENDIENTE',
      reservationStatus: retry ? 'ACTIVA' : 'VENCIDA',
      actionRaw: 'FINALIZAR',
      amount: '12.00',
      canRetry: retry,
    );

NativePaymentRecoveryResponse _approved(int payment) =>
    NativePaymentRecoveryResponse(
      attemptStatus: 'APROBADO',
      isUncertainOperation: false,
      paymentId: payment,
      status: 'APROBADO',
      orderStatus: 'CONFIRMADO',
      reservationStatus: 'APLICADA',
      actionRaw: 'FINALIZAR',
      amount: '12.00',
      canRetry: false,
    );

const _uncertain = NativePaymentRecoveryResponse(
  attemptStatus: 'CONCILIACION',
  isUncertainOperation: true,
  paymentId: 4,
  status: 'PENDIENTE',
  orderStatus: 'PENDIENTE',
  reservationStatus: 'ACTIVA',
  actionRaw: 'REVISION',
  amount: '12.00',
  canRetry: false,
);

const _caps = NativePaymentCapabilities(
  nativePaymentsEnabled: true,
  savedCardsEnabled: false,
  checkoutProAvailable: false,
  publicKey: 'fixture',
  supportedBrands: ['visa', 'master'],
  additionalAuthentication: 'NO_DISPONIBLE',
);

void main() {
  late _Storage storage;
  late _Checkout checkout;
  late _Orders orders;
  late _Gateway gateway;
  late _Bridge bridge;
  late FinancialRecoveryJournal ledger;

  /// Respuesta del servidor por clave de idempotencia y resultados que
  /// Mercado Pago dará a cada nuevo envío (OTHE = rechazo, APRO = aprobado).
  late Map<String, NativePaymentRecoveryResponse> server;
  late List<bool> nextApproves;
  late List<String> sentKeys;

  setUpAll(() {
    registerFallbackValue(CardPaymentType.creditCard);
  });

  setUp(() async {
    storage = _Storage();
    checkout = _Checkout();
    orders = _Orders();
    gateway = _Gateway();
    bridge = _Bridge();
    server = {_key: _rejected(4)};
    nextApproves = [];
    sentKeys = [];
    ledger = FinancialRecoveryJournal(
      storage,
      8,
      environmentOverride: 'staging',
      apiBaseUrlOverride: AppConfig.stagingApiUrl,
    );
    when(() => orders.getOrderTracking(17)).thenAnswer(
      (_) async => OrderTracking.fromJson({
        'total': '12.00',
        'pedido_id': 17,
        'estado': 'PENDIENTE',
        'estado_pago': 'RECHAZADO',
        'metodo': 'MERCADO_PAGO',
        'sucursal_id': 1,
      }),
    );
    when(() => gateway.getCapabilities()).thenAnswer((_) async => _caps);
    when(() => gateway.getFinancialContext()).thenAnswer(
      (_) async => FinancialContextResponse(contexto: _ctx),
    );
    when(
      () => gateway.recoverNativePayment(
        orderId: 17,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer(
      (i) async => server[i.namedArguments[#idempotencyKey] as String]!,
    );
    when(
      () => gateway.payWithCard(
        orderId: any(named: 'orderId'),
        cardToken: any(named: 'cardToken'),
        brandWireId: any(named: 'brandWireId'),
        type: any(named: 'type'),
        idempotencyKey: any(named: 'idempotencyKey'),
        financialContext: any(named: 'financialContext'),
        savedCardId: any(named: 'savedCardId'),
      ),
    ).thenAnswer((i) async {
      final key = i.namedArguments[#idempotencyKey] as String;
      sentKeys.add(key);
      final payment = 4 + sentKeys.length;
      final approve = nextApproves.removeAt(0);
      server[key] = approve ? _approved(payment) : _rejected(payment);
      return NativePaymentResponse(
        paymentId: payment,
        status: approve ? 'APROBADO' : 'RECHAZADO',
        orderStatus: approve ? 'CONFIRMADO' : 'PENDIENTE',
        reservationStatus: approve ? 'APLICADA' : 'ACTIVA',
        actionRaw: 'FINALIZAR',
        currency: 'MXN',
        amount: '12.00',
        canRetry: !approve,
      );
    });
    await PurchaseJournal(storage, 8).save(
      PurchaseReference.begin(
        21,
        'MERCADO_PAGO',
        '',
        mode: PurchaseMode.newCard,
      ).withIds(order: 17),
    );
    await ledger.recordBeforePost(
      FinancialRecoveryEntry(
        idempotencyKey: _key,
        operationType: FinancialOperationType.nativePayment,
        accountId: 8,
        environment: 'staging',
        apiBaseUrl: AppConfig.stagingApiUrl,
        createdAt: DateTime.utc(2026, 12, 17),
        orderId: 17,
        financialContext: _ctx,
      ),
    );
  });

  Future<void> mount(WidgetTester tester) async {
    final coordinator =
        FinancialCoordinator(ledger, gateway, bridge, () => true);
    final router = GoRouter(
      initialLocation: '/payments/current',
      routes: [
        GoRoute(
          path: '/payments/current',
          builder: (_, __) => const PurchaseScreen(),
        ),
        for (final path in ['/orders/:id', '/orders', '/checkout', '/home'])
          GoRoute(
            path: path,
            builder: (_, state) => Scaffold(body: Text(state.uri.path)),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financialCoordinatorProvider.overrideWithValue(coordinator),
          paymentGatewayAdapterProvider.overrideWithValue(gateway),
          authProvider.overrideWith(_Auth.new),
          secureStorageServiceProvider.overrideWithValue(storage),
          checkoutRepositoryProvider.overrideWithValue(checkout),
          ordersRepositoryProvider.overrideWithValue(orders),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectRejectedScreen() {
    expect(find.text('Pago rechazado'), findsOneWidget);
    expect(
      find.text('No se realizó ningún cargo. Puedes intentarlo nuevamente.'),
      findsOneWidget,
    );
    expect(find.text('Volver a pagar'), findsOneWidget);
    expect(find.text('Cancelar compra'), findsOneWidget);
    expect(find.text('Pago sin confirmar'), findsNothing);
  }

  Future<void> payAgain(WidgetTester tester) async {
    await tester.tap(find.text('Volver a pagar'));
    await tester.pumpAndSettle();
  }

  testWidgets('OTHE: rechazo definitivo se muestra como Pago rechazado',
      (tester) async {
    await mount(tester);
    expectRejectedScreen();
    expect(bridge.captures, 0);
    expect(sentKeys, isEmpty);
    // La referencia se conserva mientras el pedido puede reintentarse.
    expect((await ledger.findPendingForOrder(17))!.idempotencyKey, _key);
  });

  testWidgets(
      'OTHE → APRO: mismo pedido, formulario nuevo, una clave nueva y un cobro',
      (tester) async {
    nextApproves = [true];
    await mount(tester);
    expectRejectedScreen();
    await payAgain(tester);
    expect(bridge.captures, 1);
    expect(sentKeys, hasLength(1));
    expect(sentKeys.single, isNot(_key));
    expect(FinancialRecoveryJournal.validId(sentKeys.single), isTrue);
    verify(
      () => gateway.payWithCard(
        orderId: 17,
        cardToken: any(named: 'cardToken'),
        brandWireId: 'master',
        type: any(named: 'type'),
        idempotencyKey: sentKeys.single,
        financialContext: _ctx,
        savedCardId: any(named: 'savedCardId'),
      ),
    ).called(1);
    // La recuperación consulta la clave del intento nuevo, no la rechazada.
    verify(
      () => gateway.recoverNativePayment(
        orderId: 17,
        idempotencyKey: sentKeys.single,
      ),
    ).called(greaterThanOrEqualTo(1));
    expect(find.text('¡Pedido confirmado!'), findsOneWidget);
    expect(await ledger.findPendingForOrder(17), isNull);
  });

  testWidgets('OTHE → OTHE → APRO: cada reintento usa una clave distinta',
      (tester) async {
    nextApproves = [false, true];
    await mount(tester);
    await payAgain(tester);
    expectRejectedScreen();
    expect(sentKeys, hasLength(1));
    // Mientras se puede reintentar, se conserva la clave del último envío.
    expect(
      (await ledger.findPendingForOrder(17))!.idempotencyKey,
      sentKeys.single,
    );
    await payAgain(tester);
    expect(find.text('¡Pedido confirmado!'), findsOneWidget);
    expect(sentKeys, hasLength(2));
    expect({_key, ...sentKeys}, hasLength(3));
    expect(bridge.captures, 2);
  });

  testWidgets('Doble pulsación de Volver a pagar produce un solo cobro',
      (tester) async {
    nextApproves = [true];
    await mount(tester);
    final target = tester.getCenter(find.text('Volver a pagar'));
    await tester.tapAt(target);
    await tester.pump();
    await tester.tapAt(target);
    await tester.pumpAndSettle();
    expect(bridge.captures, 1);
    expect(sentKeys, hasLength(1));
  });

  testWidgets('Cerrar la captura sin pagar conserva la clave rechazada',
      (tester) async {
    bridge.userCancels = true;
    await mount(tester);
    await payAgain(tester);
    expect(bridge.captures, 1);
    expect(sentKeys, isEmpty);
    expect((await ledger.findPendingForOrder(17))!.idempotencyKey, _key);
  });

  testWidgets(
      'Volver a pagar revalida con el servidor: si ya no es reintentable no abre el formulario',
      (tester) async {
    await mount(tester);
    expectRejectedScreen();
    server[_key] = _uncertain;
    await payAgain(tester);
    expect(bridge.captures, 0);
    expect(sentKeys, isEmpty);
    expect(find.text('Pago sin confirmar'), findsOneWidget);
    expect(find.text('Volver a pagar'), findsNothing);
  });

  testWidgets('Pago realmente incierto conserva Pago sin confirmar',
      (tester) async {
    server[_key] = _uncertain;
    await mount(tester);
    expect(find.text('Pago sin confirmar'), findsOneWidget);
    expect(find.text('Pago rechazado'), findsNothing);
    expect(find.text('Volver a pagar'), findsNothing);
    expect(bridge.captures, 0);
    expect((await ledger.findPendingForOrder(17))!.idempotencyKey, _key);
  });

  testWidgets('Reserva vencida: cierre sin cargo libera la compra',
      (tester) async {
    server[_key] = _rejected(4, retry: false);
    await mount(tester);
    expect(find.text('Continuar con mi compra'), findsOneWidget);
    expect(find.text('Volver a pagar'), findsNothing);
    expect(await ledger.findPendingForOrder(17), isNull);
    expect(bridge.captures, 0);
  });

  testWidgets('Cancelar compra cancela el pedido sin borrar la referencia',
      (tester) async {
    when(() => orders.cancelOrder(17)).thenAnswer((_) async {
      server[_key] = const NativePaymentRecoveryResponse(
        attemptStatus: 'CANCELADO',
        isUncertainOperation: false,
        paymentId: 4,
        status: 'CANCELADO',
        orderStatus: 'CANCELADO',
        reservationStatus: 'LIBERADA',
        actionRaw: 'FINALIZAR',
        amount: '12.00',
        canRetry: false,
      );
      return null;
    });
    await mount(tester);
    await tester.tap(find.text('Cancelar compra'));
    await tester.pumpAndSettle();
    expect((await ledger.findPendingForOrder(17))!.idempotencyKey, _key);
    await tester.tap(find.text('Sí, cancelar'));
    await tester.pumpAndSettle();
    verify(() => orders.cancelOrder(17)).called(1);
    // El servidor confirmó el cierre sin cargo; solo entonces se libera.
    expect(await ledger.findPendingForOrder(17), isNull);
    expect(sentKeys, isEmpty);
    expect(bridge.captures, 0);
  });

  group('Revalidación desde checkout', () {
    FinancialCoordinator coordinator() =>
        FinancialCoordinator(ledger, gateway, bridge, () => true);

    test('rechazo reintentable conserva el pedido y la referencia', () async {
      expect(
        await coordinator().verify(order: 17, amount: '12.00'),
        PaymentOutcome.retry,
      );
      expect((await ledger.findPendingForOrder(17))!.idempotencyKey, _key);
      expect(bridge.captures, 0);
      expect(sentKeys, isEmpty);
    });

    test('cierre sin cargo libera la referencia', () async {
      server[_key] = _rejected(4, retry: false);
      expect(
        await coordinator().verify(order: 17, amount: '12.00'),
        PaymentOutcome.closed,
      );
      expect(await ledger.findPendingForOrder(17), isNull);
    });

    test('operación incierta sigue bloqueando', () async {
      server[_key] = _uncertain;
      expect(
        await coordinator().verify(order: 17, amount: '12.00'),
        PaymentOutcome.review,
      );
      expect((await ledger.findPendingForOrder(17))!.idempotencyKey, _key);
    });

    test('la referencia perdida de un pedido nativo se recupera como tarjeta',
        () async {
      final journal = PurchaseJournal(storage, 8);
      await journal.remove(orderId: 17);
      final ref = await referenceForOrder(journal, 17, native: true);
      expect(ref.order, 17);
      expect(ref.effectiveMode, PurchaseMode.newCard);
      expect((await journal.read(orderId: 17))!.attemptId, ref.attemptId);
      final again = await referenceForOrder(journal, 17, native: true);
      expect(again.attemptId, ref.attemptId);
    });
  });
}
