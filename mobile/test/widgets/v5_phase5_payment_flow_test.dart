// Fase 5 — Refinamiento de pagos: abandono del formulario, procesamiento en
// el botón, prevención de cobros duplicados y alta opcional tras el pago.
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/widgets/checkout_v5_widgets.dart';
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
import 'dart:async';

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
  bool? lastOfferSave;
  String? saveToken;
  bool unavailable = false;
  Completer<void>? gate;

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
    lastOfferSave = offerSave;
    if (gate != null) await gate!.future;
    if (unavailable) throw const CardCaptureUnavailableException();
    if (userCancels) return null;
    return {
      'mode': mode,
      'brand': 'master',
      'type': 'credit_card',
      'token': 'tok${'a' * 29}',
      if (saveToken != null) 'saveToken': saveToken!,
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

final _ctx = 'b' * 64;

NativePaymentCapabilities _caps({bool wallet = false}) =>
    NativePaymentCapabilities(
      nativePaymentsEnabled: true,
      savedCardsEnabled: wallet,
      checkoutProAvailable: false,
      publicKey: 'fixture',
      supportedBrands: const ['visa', 'master'],
      additionalAuthentication: 'NO_DISPONIBLE',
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

OrderTracking _tracking({String payment = 'SIN_PAGO'}) =>
    OrderTracking.fromJson({
      'total': '12.00',
      'pedido_id': 17,
      'estado': 'PENDIENTE',
      'estado_pago': payment,
      'metodo': 'MERCADO_PAGO',
      'sucursal_id': 1,
    });

void main() {
  late _Storage storage;
  late _Checkout checkout;
  late _Orders orders;
  late _Gateway gateway;
  late _Bridge bridge;
  late FinancialRecoveryJournal ledger;
  late PurchaseJournal purchases;
  late PurchaseReference reference;
  late List<String> sentKeys;
  late Map<String, NativePaymentRecoveryResponse> server;
  late bool payThrows;

  setUpAll(() {
    registerFallbackValue(CardPaymentType.creditCard);
  });

  setUp(() async {
    storage = _Storage();
    checkout = _Checkout();
    orders = _Orders();
    gateway = _Gateway();
    bridge = _Bridge();
    sentKeys = [];
    server = {};
    payThrows = false;
    ledger = FinancialRecoveryJournal(
      storage,
      8,
      environmentOverride: 'staging',
      apiBaseUrlOverride: AppConfig.stagingApiUrl,
    );
    purchases = PurchaseJournal(storage, 8);
    reference = PurchaseReference.begin(
      21,
      'MERCADO_PAGO',
      '',
      mode: PurchaseMode.newCard,
    );
    await purchases.save(reference);
    when(
      () => checkout.confirmCheckout(
        quotationId: any(named: 'quotationId'),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => 17);
    when(() => orders.getOrderTracking(17))
        .thenAnswer((_) async => _tracking());
    when(() => orders.cancelOrder(17)).thenAnswer((_) async => null);
    when(() => gateway.getCapabilities()).thenAnswer((_) async => _caps());
    when(() => gateway.getFinancialContext()).thenAnswer(
      (_) async => FinancialContextResponse(contexto: _ctx),
    );
    when(
      () => gateway.recoverNativePayment(
        orderId: 17,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((i) async {
      final key = i.namedArguments[#idempotencyKey] as String;
      final known = server[key];
      if (known == null) {
        throw const AppException(
          type: AppErrorType.notFound,
          statusCode: 404,
          message: 'No encontrado',
        );
      }
      return known;
    });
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
      if (payThrows) {
        throw const AppException(type: AppErrorType.timeout, message: 'Tiempo');
      }
      server[key] = _approved(40);
      return const NativePaymentResponse(
        paymentId: 40,
        status: 'APROBADO',
        orderStatus: 'CONFIRMADO',
        reservationStatus: 'APLICADA',
        actionRaw: 'FINALIZAR',
        currency: 'MXN',
        amount: '12.00',
        canRetry: false,
      );
    });
  });

  /// Checkout simulado que abre la compra como lo hace el real: `push` y
  /// espera el resultado.
  Future<void> mount(WidgetTester tester) async {
    final coordinator =
        FinancialCoordinator(ledger, gateway, bridge, () => true);
    final router = GoRouter(
      initialLocation: '/checkout',
      routes: [
        GoRoute(
          path: '/checkout',
          builder: (_, __) => const _FakeCheckout(),
        ),
        GoRoute(
          path: '/payments/current',
          pageBuilder: (_, state) => CustomTransitionPage<Object?>(
            key: state.pageKey,
            opaque: false,
            transitionsBuilder: (_, __, ___, child) => child,
            child: PurchaseScreen(
              start: true,
              attemptId: (state.extra! as PurchaseRouteArgs).attemptId,
            ),
          ),
        ),
        for (final path in ['/orders/:id', '/orders', '/home'])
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

  Future<void> pay(WidgetTester tester) async {
    _FakeCheckout.attemptId = reference.attemptId;
    await tester.tap(find.text('Pagar'));
    await tester.pumpAndSettle();
  }

  group('Cancelación del formulario de pago', () {
    testWidgets(
        'cerrar el formulario antes de enviar: sin cobro, pedido cancelado y regreso al checkout',
        (tester) async {
      bridge.userCancels = true;
      await mount(tester);
      await pay(tester);
      expect(bridge.captures, 1);
      expect(sentKeys, isEmpty);
      verifyNever(
        () => gateway.payWithCard(
          orderId: any(named: 'orderId'),
          cardToken: any(named: 'cardToken'),
          brandWireId: any(named: 'brandWireId'),
          type: any(named: 'type'),
          idempotencyKey: any(named: 'idempotencyKey'),
          financialContext: any(named: 'financialContext'),
          savedCardId: any(named: 'savedCardId'),
        ),
      );
      // La reserva se libera con el contrato existente de cancelación.
      verify(() => orders.cancelOrder(17)).called(1);
      expect(await ledger.findPendingForOrder(17), isNull);
      expect(await purchases.read(attemptId: reference.attemptId), isNull);
      expect(find.text('Pago sin confirmar'), findsNothing);
      expect(
        find.text('resultado: ${PurchaseScreen.abandonedResult}'),
        findsOneWidget,
      );
    });

    testWidgets(
        'si la cancelación del pedido falla, se conserva y se ofrece continuar o cancelar',
        (tester) async {
      bridge.userCancels = true;
      when(() => orders.cancelOrder(17)).thenThrow(
        const AppException(type: AppErrorType.network, message: 'Red'),
      );
      await mount(tester);
      await pay(tester);
      expect(sentKeys, isEmpty);
      expect(
        find.text(
          'Cerraste el formulario de tarjeta. No se envió el pago ni se realizó ningún cargo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Continuar'), findsOneWidget);
      expect(find.text('Cancelar compra'), findsOneWidget);
      expect(await purchases.read(attemptId: reference.attemptId), isNotNull);
    });

    testWidgets(
        'pago enviado con resultado incierto: no se cancela y se conserva la referencia',
        (tester) async {
      payThrows = true;
      await mount(tester);
      await pay(tester);
      expect(sentKeys, hasLength(1));
      verifyNever(() => orders.cancelOrder(any()));
      final entry = await ledger.findPendingForOrder(17);
      expect(entry, isNotNull);
      expect(entry!.idempotencyKey, sentKeys.single);
      expect(
        find.text('resultado: ${PurchaseScreen.abandonedResult}'),
        findsNothing,
      );
    });

    testWidgets(
        'con un intento registrado, cerrar el formulario nunca cancela el pedido',
        (tester) async {
      bridge.userCancels = true;
      await purchases.save(reference.withIds(order: 17));
      await ledger.recordBeforePost(
        FinancialRecoveryEntry(
          idempotencyKey: '186f2444-caf3-49b6-b303-daa973da965a',
          operationType: FinancialOperationType.nativePayment,
          accountId: 8,
          environment: 'staging',
          apiBaseUrl: AppConfig.stagingApiUrl,
          createdAt: DateTime.utc(2026, 12, 20),
          orderId: 17,
          financialContext: _ctx,
        ),
      );
      server['186f2444-caf3-49b6-b303-daa973da965a'] =
          const NativePaymentRecoveryResponse(
        attemptStatus: 'RECHAZADO',
        isUncertainOperation: false,
        paymentId: 39,
        status: 'RECHAZADO',
        orderStatus: 'PENDIENTE',
        reservationStatus: 'ACTIVA',
        actionRaw: 'FINALIZAR',
        amount: '12.00',
        canRetry: true,
      );
      when(() => orders.getOrderTracking(17))
          .thenAnswer((_) async => _tracking(payment: 'RECHAZADO'));
      await mount(tester);
      await pay(tester);
      expect(find.text('Pago rechazado'), findsOneWidget);
      await tester.tap(find.text('Volver a pagar'));
      await tester.pumpAndSettle();
      expect(bridge.captures, 1);
      expect(sentKeys, isEmpty);
      verifyNever(() => orders.cancelOrder(any()));
      expect(
        (await ledger.findPendingForOrder(17))!.idempotencyKey,
        '186f2444-caf3-49b6-b303-daa973da965a',
      );
    });
  });

  group('Cambio de orientación durante la captura', () {
    testWidgets(
        'Activity recreada (cierre no disponible): sin cobro, pedido liberado y sin pantalla antigua',
        (tester) async {
      bridge.unavailable = true;
      await mount(tester);
      await pay(tester);
      expect(bridge.captures, 1);
      expect(sentKeys, isEmpty);
      verify(() => orders.cancelOrder(17)).called(1);
      expect(find.text('Preparando tu pago'), findsNothing);
      expect(find.text('Pago sin confirmar'), findsNothing);
      expect(
        find.text('resultado: ${PurchaseScreen.abandonedResult}'),
        findsOneWidget,
      );
    });

    testWidgets(
        'rotar y reanudar mientras el formulario está abierto no relanza la captura ni cobra',
        (tester) async {
      bridge
        ..gate = Completer<void>()
        ..userCancels = true;
      await mount(tester);
      _FakeCheckout.attemptId = reference.attemptId;
      await tester.tap(find.text('Pagar'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(bridge.captures, 1);
      // Vertical → horizontal → vertical con reconstrucción completa.
      tester.view.physicalSize = const Size(2400, 1080);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pump(const Duration(milliseconds: 50));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.view.physicalSize = const Size(1080, 2400);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Preparando tu pago'), findsNothing);
      expect(bridge.captures, 1);
      bridge.gate!.complete();
      await tester.pumpAndSettle();
      expect(bridge.captures, 1);
      expect(sentKeys, isEmpty);
      verify(
        () => checkout.confirmCheckout(
          quotationId: any(named: 'quotationId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
      expect(find.text('Preparando tu pago'), findsNothing);
    });
  });

  group('Procesamiento sin pantalla intermedia', () {
    testWidgets(
        'aprobado: un solo cobro y éxito directo, sin «Preparando tu pago»',
        (tester) async {
      await mount(tester);
      _FakeCheckout.attemptId = reference.attemptId;
      await tester.tap(find.text('Pagar'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.text('Preparando tu pago'), findsNothing);
      }
      await tester.pumpAndSettle();
      expect(sentKeys, hasLength(1));
      expect(bridge.captures, 1);
      expect(find.text('¡Pedido confirmado!'), findsOneWidget);
      verifyNever(() => orders.cancelOrder(any()));
    });

    testWidgets('sin capacidad de cartera no se ofrece guardar la tarjeta',
        (tester) async {
      bridge.saveToken = 'sav${'c' * 29}';
      await mount(tester);
      await pay(tester);
      expect(bridge.lastOfferSave, isFalse);
      verifyNever(
        () => gateway.saveTokenizedCard(
          cardToken: any(named: 'cardToken'),
          idempotencyKey: any(named: 'idempotencyKey'),
          financialContext: any(named: 'financialContext'),
        ),
      );
    });

    testWidgets(
        'guardar tarjeta elegida: alta con token y clave propios solo tras el pago aprobado',
        (tester) async {
      AppConfig.debugOffersSavedCards = true;
      addTearDown(() => AppConfig.debugOffersSavedCards = false);
      when(() => gateway.getCapabilities())
          .thenAnswer((_) async => _caps(wallet: true));
      when(
        () => gateway.saveTokenizedCard(
          cardToken: any(named: 'cardToken'),
          idempotencyKey: any(named: 'idempotencyKey'),
          financialContext: any(named: 'financialContext'),
        ),
      ).thenAnswer(
        (_) async => const SavedCard(
          id: '0b5c3f5e-2c1a-4c1e-9a43-0f2d0e5f8a11',
          sdkCardId: 'sdk-1',
          brand: CardBrand.mastercard,
          lastFour: '4444',
          expirationMonth: 12,
          expirationYear: 2030,
        ),
      );
      bridge.saveToken = 'sav${'c' * 29}';
      await mount(tester);
      await pay(tester);
      expect(bridge.lastOfferSave, isTrue);
      expect(find.text('¡Pedido confirmado!'), findsOneWidget);
      final call = verify(
        () => gateway.saveTokenizedCard(
          cardToken: captureAny(named: 'cardToken'),
          idempotencyKey: captureAny(named: 'idempotencyKey'),
          financialContext: _ctx,
        ),
      )..called(1);
      expect(call.captured[0], 'sav${'c' * 29}');
      expect(call.captured[1], isNot(sentKeys.single));
      expect(sentKeys, hasLength(1));
    });
  });

  group('V5.0 sin tarjetas guardadas', () {
    testWidgets(
        'aunque el backend permita la cartera no se ofrece guardar ni se registra',
        (tester) async {
      expect(AppConfig.offersSavedCards, isFalse);
      when(() => gateway.getCapabilities())
          .thenAnswer((_) async => _caps(wallet: true));
      bridge.saveToken = 'sav${'c' * 29}';
      await mount(tester);
      await pay(tester);
      expect(bridge.lastOfferSave, isFalse);
      expect(find.text('¡Pedido confirmado!'), findsOneWidget);
      verifyNever(
        () => gateway.saveTokenizedCard(
          cardToken: any(named: 'cardToken'),
          idempotencyKey: any(named: 'idempotencyKey'),
          financialContext: any(named: 'financialContext'),
        ),
      );
    });
  });

  group('MorphingPayButton', () {
    Future<void> pumpButton(
      WidgetTester tester, {
      required bool processing,
      required VoidCallback onPressed,
      bool reduceMotion = false,
    }) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduceMotion),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 320,
                    child: MorphingPayButton(
                      label: r'Pagar $12.00',
                      processing: processing,
                      onPressed: onPressed,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    double width(WidgetTester tester) =>
        tester.getSize(find.byKey(const ValueKey('morphing-pay-button'))).width;

    testWidgets('se contrae a cápsula con puntos y sin texto ni spinner',
        (tester) async {
      var taps = 0;
      await pumpButton(tester, processing: false, onPressed: () => taps++);
      expect(width(tester), 320);
      expect(find.text(r'Pagar $12.00'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('morphing-pay-button')));
      expect(taps, 1);
      await pumpButton(tester, processing: true, onPressed: () => taps++);
      await tester.pump(const Duration(milliseconds: 190));
      expect(width(tester), lessThan(320));
      expect(width(tester), greaterThan(MorphingPayButton.capsuleWidth));
      await tester.pump(const Duration(milliseconds: 200));
      expect(width(tester), MorphingPayButton.capsuleWidth);
      expect(
        find.byKey(const ValueKey('morphing-pay-worm')),
        findsOneWidget,
      );
      expect(find.text(r'Pagar $12.00'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('Procesando'), findsNothing);
      // Deshabilitado mientras procesa: un segundo toque no repite el pago.
      await tester.tap(
        find.byKey(const ValueKey('morphing-pay-button')),
        warnIfMissed: false,
      );
      expect(taps, 1);
      final color = tester
          .widget<Material>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('morphing-pay-button')),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color;
      expect(color, MorphingPayButton.processingColor);
      // Liberar los controladores con la animación en curso.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('con movimiento reducido el cambio es inmediato',
        (tester) async {
      await pumpButton(
        tester,
        processing: false,
        onPressed: () {},
        reduceMotion: true,
      );
      await pumpButton(
        tester,
        processing: true,
        onPressed: () {},
        reduceMotion: true,
      );
      await tester.pump();
      expect(width(tester), MorphingPayButton.capsuleWidth);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('al terminar sin éxito vuelve al botón completo',
        (tester) async {
      await pumpButton(tester, processing: true, onPressed: () {});
      await tester.pump(const Duration(milliseconds: 400));
      await pumpButton(tester, processing: false, onPressed: () {});
      await tester.pumpAndSettle();
      expect(width(tester), 320);
      expect(find.text(r'Pagar $12.00'), findsOneWidget);
    });
  });
}

class _FakeCheckout extends StatefulWidget {
  const _FakeCheckout();
  static String? attemptId;

  @override
  State<_FakeCheckout> createState() => _FakeCheckoutState();
}

class _FakeCheckoutState extends State<_FakeCheckout> {
  Object? result;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(
          children: [
            TextButton(
              onPressed: () async {
                final value = await context.push<Object?>(
                  '/payments/current',
                  extra: PurchaseRouteArgs(
                    attemptId: _FakeCheckout.attemptId,
                    start: true,
                  ),
                );
                if (mounted) setState(() => result = value);
              },
              child: const Text('Pagar'),
            ),
            if (result != null) Text('resultado: $result'),
          ],
        ),
      );
}
