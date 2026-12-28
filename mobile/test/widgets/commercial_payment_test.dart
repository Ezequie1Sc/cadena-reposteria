import 'package:dulcegestion_mobile/features/payments/data/financial_coordinator.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/checkout/data/repositories/checkout_repository.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:dulcegestion_mobile/features/orders/data/repositories/orders_repository.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/purchase_screen.dart';
import 'package:dulcegestion_mobile/shared/providers/core_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class _Capture extends NativePaymentBridge {
  @override
  Future<Map<String, String>?> launchSecureCardCapture({
    required String publicKey,
    required String mode,
    String amountLabel = '',
    String sdkCardId = '',
    String lastFour = '',
    bool offerSave = false,
  }) async =>
      {
        'token': 'syntheticPaymentFixture',
        'mode': mode,
        'brand': 'visa',
        'type': 'credit_card',
      };
}

class _Checkout extends Mock implements CheckoutRepository {}

class _Orders extends Mock implements OrdersRepository {}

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

void main() {
  late _Storage storage;
  late _Checkout checkout;
  late _Orders orders;
  late PurchaseJournal journal;
  late PurchaseReference op;
  setUp(() {
    storage = _Storage();
    checkout = _Checkout();
    orders = _Orders();
    journal = PurchaseJournal(storage, 8);
    op = PurchaseReference.begin(21, 'MERCADO_PAGO', '');
  });
  void tracking(String status, {String method = 'MERCADO_PAGO'}) {
    when(() => orders.getOrderTracking(17)).thenAnswer(
      (_) async => OrderTracking.fromJson({
        'total': '12.00',
        'pedido_id': 17,
        'estado': 'RECIBIDO',
        'estado_pago': status,
        'metodo': method,
        'sucursal_id': 1,
      }),
    );
  }

  HostedAttempt attempt(String status) => HostedAttempt(
        9,
        status,
        status,
        DateTime.now().toUtc().add(const Duration(minutes: 5)),
        null,
        action: status == 'APROBADO' ? 'FINALIZAR' : '',
        orderStatus: 'CONFIRMADO',
        reservationStatus: 'APLICADA',
      );
  Future<void> mount(
    WidgetTester tester, {
    bool start = false,
    FinancialCoordinator? coordinator,
  }) async {
    final router = GoRouter(
      initialLocation: '/payments/current',
      routes: [
        GoRoute(
          path: '/payments/current',
          builder: (_, __) => PurchaseScreen(start: start),
        ),
        for (final path in [
          '/orders/:id',
          '/order-confirmation/:id',
          '/payments/spei/:id',
          '/orders',
          '/checkout',
          '/home',
        ])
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
          if (coordinator != null)
            financialCoordinatorProvider.overrideWithValue(coordinator),
          paymentGatewayAdapterProvider
              .overrideWithValue(const DisabledNativePaymentGatewayAdapter()),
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

  for (final mode in [PurchaseMode.newCard, PurchaseMode.savedCard]) {
    testWidgets(
        'PurchaseScreen conserva $mode, confirma el pedido y evita Checkout Pro',
        (tester) async {
      final gateway = _Gateway();
      const card = SavedCard(
        id: '10000000-0000-4000-8000-000000000001',
        sdkCardId: 'sdk',
        brand: CardBrand.visa,
        lastFour: '1234',
        expirationMonth: 12,
        expirationYear: 2099,
      );
      final saved = mode == PurchaseMode.savedCard ? card.id : null;
      final ref = PurchaseReference.begin(
        21,
        'MERCADO_PAGO',
        '',
        mode: mode,
        cardId: saved,
      );
      await journal.save(ref);
      tracking('SIN_PAGO');
      when(
        () => checkout.confirmCheckout(
          quotationId: 21,
          idempotencyKey: ref.key,
        ),
      ).thenAnswer((_) async => 17);
      when(() => gateway.getCapabilities()).thenAnswer(
        (_) async => const NativePaymentCapabilities(
          nativePaymentsEnabled: true,
          savedCardsEnabled: true,
          checkoutProAvailable: false,
          publicKey: 'fixture',
          supportedBrands: ['visa'],
        ),
      );
      when(() => gateway.getFinancialContext()).thenAnswer(
        (_) async => FinancialContextResponse(contexto: 'a' * 64),
      );
      when(() => gateway.listSavedCards()).thenAnswer((_) async => [card]);
      final ledger = FinancialRecoveryJournal(
        storage,
        8,
        environmentOverride: 'staging',
        apiBaseUrlOverride: AppConfig.stagingApiUrl,
      );
      final coordinator =
          FinancialCoordinator(ledger, gateway, _Capture(), () => true);
      var count = 0;
      String? key;
      when(
        () => gateway.payWithCard(
          financialContext: 'a' * 64,
          orderId: 17,
          cardToken: 'syntheticPaymentFixture',
          brandWireId: 'visa',
          type: CardPaymentType.creditCard,
          idempotencyKey: any(named: 'idempotencyKey'),
          savedCardId: saved,
        ),
      ).thenAnswer((invocation) async {
        count++;
        key = invocation.namedArguments[#idempotencyKey] as String;
        expect((await ledger.findPendingForOrder(17))?.idempotencyKey, key);
        return const NativePaymentResponse(
          paymentId: 4,
          status: 'APROBADO',
          orderStatus: 'CONFIRMADO',
          reservationStatus: 'APLICADA',
          actionRaw: 'FINALIZAR',
          currency: 'MXN',
          amount: '12.00',
          canRetry: false,
        );
      });
      when(
        () => gateway.recoverNativePayment(
          orderId: 17,
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((invocation) async {
        expect(invocation.namedArguments[#idempotencyKey], key);
        return const NativePaymentRecoveryResponse(
          attemptStatus: 'APROBADO',
          isUncertainOperation: false,
          paymentId: 4,
          status: 'APROBADO',
          orderStatus: 'CONFIRMADO',
          reservationStatus: 'APLICADA',
          actionRaw: 'FINALIZAR',
          amount: '12.00',
          canRetry: false,
        );
      });
      await mount(tester, start: true, coordinator: coordinator);
      expect(count, 1);
      expect(find.text('¡Pedido confirmado!'), findsOneWidget);
      expect(await ledger.listAll(), isEmpty);
      verifyNever(() => checkout.checkoutPro(17));
      verifyNever(
        () => checkout.checkoutPro(17, creationKey: any(named: 'creationKey')),
      );
    });
  }
  test(
      'El diario conserva ambas claves después del reinicio y separa las cuentas',
      () async {
    await journal.save(op.withIds(order: 17, payment: 9));
    final restored = await PurchaseJournal(storage, 8).read();
    expect(restored!.key, op.key);
    expect(restored.payKey, op.payKey);
    expect(op.key, isNot(op.payKey));
    expect(restored.payment, 9);
    expect(await PurchaseJournal(storage, 3).read(), isNull);
  });
  test('Solo abre HTTPS de Checkout Pro y nunca una URL vencida', () {
    for (final url in [
      'http://www.mercadopago.com/pay',
      'https://www.mercadopago.com.mx.example/pay',
      'https://name@www.mercadopago.com.mx/pay',
      'https://www.mercadopago.com:123/pay',
      'data:text/plain,hi',
    ]) {
      expect(HostedAttempt.authorizedUrl(url), isNull);
    }
    final url = HostedAttempt.authorizedUrl(
      'https://www.mercadopago.com.mx/checkout/v1/redirect',
    );
    expect(url, isNotNull);
    expect(
      HostedAttempt(1, 'PENDIENTE', 'PENDIENTE', DateTime.utc(2000), url)
          .canOpen,
      isFalse,
    );
  });
  test('SPEI necesita un destinatario y CLABE válida', () {
    expect(const TransferInstructions('', '', '', '').valid, isFalse);
    expect(
      const TransferInstructions(
        'Banco de prueba',
        'Fixture',
        '000000000000000000',
        'Pedido',
      ).valid,
      isFalse,
    );
  });
  for (final pair in {
    'APROBADO': '¡Pedido confirmado!',
    'RECHAZADO': 'Pago rechazado',
    'CANCELADO': 'Pago cancelado',
    'VENCIDO': 'El pago ha vencido',
    'DESCONOCIDO': 'Pago sin confirmar',
  }.entries) {
    testWidgets('Recuperar ${pair.key} consulta el intento existente sin POST',
        (tester) async {
      await journal.save(op.withIds(order: 17, payment: 9));
      tracking(pair.key);
      when(() => checkout.checkoutPro(17, payment: 9))
          .thenAnswer((_) async => attempt(pair.key));
      await mount(tester);
      expect(find.text(pair.value), findsOneWidget);
      verifyNever(
        () => checkout.confirmCheckout(
          quotationId: any(named: 'quotationId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      );
      verifyNever(
        () => checkout.checkoutPro(17, creationKey: any(named: 'creationKey')),
      );
      await tester.tap(find.text('Ver mi pedido'));
      await tester.pumpAndSettle();
      expect(find.text('/orders/17'), findsOneWidget);
      expect(
        await journal.read(),
        pair.key == 'DESCONOCIDO' ? isNotNull : isNull,
      );
    });
  }
  testWidgets(
      'Compra sin respuesta conserva la cotización y la clave antes de cualquier reintento',
      (tester) async {
    await journal.save(op);
    when(
      () => checkout.confirmCheckout(quotationId: 21, idempotencyKey: op.key),
    ).thenThrow(
      const AppException(
        type: AppErrorType.ambiguousCommercial,
        message: 'Fixture',
      ),
    );
    await mount(tester);
    verifyZeroInteractions(checkout);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect((await journal.read())!.key, op.key);
    verify(
      () => checkout.confirmCheckout(quotationId: 21, idempotencyKey: op.key),
    ).called(1);
  });
  testWidgets(
      'El primer intento parte de SIN_PAGO, 404 y la misma clave; 503 conserva el pedido',
      (tester) async {
    await journal.save(op);
    when(
      () => checkout.confirmCheckout(quotationId: 21, idempotencyKey: op.key),
    ).thenAnswer((_) async => 17);
    tracking('SIN_PAGO');
    when(() => checkout.checkoutPro(17)).thenThrow(
      const AppException(type: AppErrorType.notFound, message: 'Fixture'),
    );
    when(() => checkout.checkoutPro(17, creationKey: op.payKey)).thenThrow(
      const AppException(
        type: AppErrorType.serviceUnavailable,
        message: 'Fixture',
      ),
    );
    await mount(tester, start: true);
    expect(find.textContaining('en conciliación'), findsOneWidget);
    expect((await journal.read())!.order, 17);
    await tester.tap(find.text('Volver a consultar'));
    await tester.pumpAndSettle();
    verify(
      () => checkout.confirmCheckout(quotationId: 21, idempotencyKey: op.key),
    ).called(1);
    verify(() => checkout.checkoutPro(17, creationKey: op.payKey)).called(1);
  });
  testWidgets(
      'El efectivo registra el pedido por pagar y navega a la confirmación',
      (tester) async {
    await journal.save(
      PurchaseReference.begin(21, 'CONTRA_ENTREGA', '').withIds(order: 17),
    );
    tracking('SIN_PAGO', method: 'CONTRA_ENTREGA');
    await mount(tester);
    expect(find.text('/order-confirmation/17'), findsOneWidget);
    verifyZeroInteractions(checkout);
  });
  testWidgets(
      'Volver del navegador consulta el mismo pago y conserva el pedido',
      (tester) async {
    await journal.save(op);
    tracking('SIN_PAGO');
    when(
      () => checkout.confirmCheckout(quotationId: 21, idempotencyKey: op.key),
    ).thenAnswer((_) async => 17);
    when(() => checkout.checkoutPro(17)).thenThrow(
      const AppException(type: AppErrorType.notFound, message: 'Sin intento'),
    );
    final hosted = HostedAttempt(
      9,
      'PENDIENTE',
      'PENDIENTE',
      DateTime.now().add(const Duration(hours: 1)),
      Uri.https('www.mercadopago.com.mx', '/checkout/prueba'),
    );
    when(() => checkout.checkoutPro(17, creationKey: op.payKey))
        .thenAnswer((_) async => hosted);
    const channel = MethodChannel('dulcegestion/checkout');
    final launches = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      launches.add(call);
      expect((await journal.read())!.payment, 9);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await mount(tester, start: true);
    expect(launches.single.arguments, hosted.url.toString());
    expect(find.text('¡Pedido confirmado!'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tracking('APROBADO');
    when(() => checkout.checkoutPro(17, payment: 9))
        .thenAnswer((_) async => attempt('APROBADO'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('¡Pedido confirmado!'), findsOneWidget);
    expect(launches, hasLength(1));
    verify(
      () => checkout.confirmCheckout(quotationId: 21, idempotencyKey: op.key),
    ).called(1);
    verify(() => checkout.checkoutPro(17, creationKey: op.payKey)).called(1);
    verify(() => checkout.checkoutPro(17, payment: 9)).called(1);
  });

  testWidgets(
      'Una respuesta 404 con otro pago pendiente impide crear un intento',
      (tester) async {
    await journal.save(op.withIds(order: 17));
    tracking('PENDIENTE');
    when(() => checkout.checkoutPro(17)).thenThrow(
      const AppException(type: AppErrorType.notFound, message: 'Sin intento'),
    );
    await mount(tester, start: true);
    verify(() => checkout.checkoutPro(17)).called(1);
    verifyNoMoreInteractions(checkout);
    expect(find.text('Pago sin confirmar'), findsOneWidget);
    expect((await journal.read())!.order, 17);
  });

  testWidgets('Un estado desfasado mantiene el pago en conciliación',
      (tester) async {
    await journal.save(op.withIds(order: 17, payment: 9));
    tracking('PENDIENTE');
    when(() => checkout.checkoutPro(17, payment: 9))
        .thenAnswer((_) async => attempt('APROBADO'));
    await mount(tester);
    expect(find.text('¡Pedido confirmado!'), findsNothing);
    expect(find.textContaining('conciliando'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
