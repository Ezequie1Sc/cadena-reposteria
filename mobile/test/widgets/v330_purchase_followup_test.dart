// V3.3.0 — Estados de seguimiento del pago nativo en PurchaseScreen:
// verificación bancaria 3DS pendiente y verificación REC-01 con consentimiento.
import 'package:dulcegestion_mobile/core/config/app_config.dart';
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
import 'package:dulcegestion_mobile/features/payments/data/financial_coordinator.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/three_ds_challenge.dart';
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
  bool threeDs = false;
  bool unavailable = false;
  int presented = 0;
  int captures = 0;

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
    return null;
  }

  @override
  Future<ThreeDsViewOutcome> presentThreeDsChallenge(
    ThreeDsChallengePage page,
  ) async {
    presented++;
    return ThreeDsViewOutcome.closed;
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

const _challenge = NativePaymentRecoveryResponse(
  attemptStatus: 'CHALLENGE_PENDIENTE',
  isUncertainOperation: false,
  paymentId: 4,
  status: 'PENDIENTE',
  orderStatus: 'PENDIENTE',
  reservationStatus: 'ACTIVA',
  actionRaw: 'REVISION',
  amount: '12.00',
  canRetry: false,
);

NativePaymentCapabilities _caps(String auth) => NativePaymentCapabilities(
      nativePaymentsEnabled: true,
      savedCardsEnabled: false,
      checkoutProAvailable: false,
      publicKey: 'fixture',
      supportedBrands: const ['visa'],
      additionalAuthentication: auth,
    );

void main() {
  late _Storage storage;
  late _Checkout checkout;
  late _Orders orders;
  late _Gateway gateway;
  late _Bridge bridge;
  late FinancialRecoveryJournal ledger;

  setUpAll(() {
    registerFallbackValue(CardPaymentType.creditCard);
  });

  setUp(() async {
    storage = _Storage();
    checkout = _Checkout();
    orders = _Orders();
    gateway = _Gateway();
    bridge = _Bridge();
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
        'estado': 'RECIBIDO',
        'estado_pago': 'PENDIENTE',
        'metodo': 'MERCADO_PAGO',
        'sucursal_id': 1,
      }),
    );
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

  Future<void> mount(WidgetTester tester, {bool start = false}) async {
    final coordinator =
        FinancialCoordinator(ledger, gateway, bridge, () => true);
    final router = GoRouter(
      initialLocation: '/payments/current',
      routes: [
        GoRoute(
          path: '/payments/current',
          builder: (_, __) => PurchaseScreen(start: start),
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

  void neverCharges() {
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
    expect(bridge.captures, 0);
  }

  testWidgets(
      'Tarjeta nueva: si el formulario no abre se informa y no se cobra',
      (tester) async {
    await ledger.closeConfirmed(_key);
    when(() => orders.getOrderTracking(17)).thenAnswer(
      (_) async => OrderTracking.fromJson({
        'total': '12.00',
        'pedido_id': 17,
        'estado': 'RECIBIDO',
        'estado_pago': 'SIN_PAGO',
        'metodo': 'MERCADO_PAGO',
        'sucursal_id': 1,
      }),
    );
    when(() => gateway.getCapabilities())
        .thenAnswer((_) async => _caps('NO_DISPONIBLE'));
    when(() => gateway.getFinancialContext()).thenAnswer(
      (_) async => FinancialContextResponse(contexto: _ctx),
    );
    bridge.unavailable = true;
    await mount(tester, start: true);
    expect(bridge.captures, 1);
    expect(
      find.textContaining('No pudimos abrir el formulario seguro de tarjeta'),
      findsOneWidget,
    );
    expect(find.textContaining('No se realizó ningún cargo'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    expect(await ledger.findPendingForOrder(17), isNull);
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
  });

  testWidgets(
      'Verificación bancaria pendiente sin 3DS habilitado no ofrece pagar otra vez',
      (tester) async {
    when(() => gateway.getCapabilities())
        .thenAnswer((_) async => _caps('NO_DISPONIBLE'));
    when(
      () => gateway.recoverNativePayment(orderId: 17, idempotencyKey: _key),
    ).thenAnswer((_) async => _challenge);
    await mount(tester);
    expect(find.text('Verificación bancaria pendiente'), findsOneWidget);
    expect(
      find.textContaining('no necesitas realizar otro pago'),
      findsNothing,
    );
    expect(find.textContaining('Tu pago no fue rechazado'), findsOneWidget);
    expect(find.text('Completar verificación bancaria'), findsNothing);
    expect(find.text('Confirmar nuevo intento'), findsNothing);
    expect(find.text('Continuar'), findsNothing);
    expect(find.text('Volver a consultar'), findsOneWidget);
    neverCharges();
  });

  testWidgets(
      'Con 3DS_2_0 la verificación usa la clave original y luego consulta',
      (tester) async {
    bridge.threeDs = true;
    when(() => gateway.getCapabilities())
        .thenAnswer((_) async => _caps('3DS_2_0'));
    when(
      () => gateway.recoverNativePayment(orderId: 17, idempotencyKey: _key),
    ).thenAnswer((_) async => _challenge);
    when(
      () => gateway.requestThreeDsChallenge(
        orderId: 17,
        paymentId: 4,
        idempotencyKey: _key,
      ),
    ).thenAnswer((_) async => const ThreeDsChallengeRefresh());
    await mount(tester);
    expect(find.text('Verificación bancaria pendiente'), findsOneWidget);
    expect(find.textContaining('Complétala para continuar'), findsOneWidget);
    await tester.tap(find.text('Completar verificación bancaria'));
    await tester.pumpAndSettle();
    verify(
      () => gateway.requestThreeDsChallenge(
        orderId: 17,
        paymentId: 4,
        idempotencyKey: _key,
      ),
    ).called(1);
    expect(bridge.presented, 0);
    expect(find.text('Verificación bancaria pendiente'), findsOneWidget);
    expect(find.text('¡Pedido confirmado!'), findsNothing);
    neverCharges();
  });

  testWidgets('Intento sin registro (404) pide verificar y respeta la negativa',
      (tester) async {
    when(() => gateway.getCapabilities())
        .thenAnswer((_) async => _caps('NO_DISPONIBLE'));
    when(
      () => gateway.recoverNativePayment(orderId: 17, idempotencyKey: _key),
    ).thenThrow(
      const AppException(
        type: AppErrorType.notFound,
        statusCode: 404,
        message: 'Intento no encontrado',
      ),
    );
    when(
      () => gateway.resolveNativePayment(
        orderId: 17,
        idempotencyKey: _key,
        financialContext: _ctx,
      ),
    ).thenAnswer(
      (_) async => FinancialResolutionResponse(
        contexto: _ctx,
        clave: _key,
        pedidoId: 17,
        importe: '12.00',
        moneda: 'MXN',
      ),
    );
    await mount(tester);
    expect(find.text('Operación por verificar'), findsOneWidget);
    await tester.tap(find.text('Verificar intento anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Intento anterior cerrado'), findsOneWidget);
    expect(find.textContaining('no generó ningún cargo'), findsOneWidget);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se realizó ningún cargo'), findsOneWidget);
    expect(find.text('Verificar intento anterior'), findsOneWidget);
    expect((await ledger.findPendingForOrder(17))!.idempotencyKey, _key);
    neverCharges();
  });

  testWidgets('Resolución incompatible no muestra consentimiento',
      (tester) async {
    when(() => gateway.getCapabilities())
        .thenAnswer((_) async => _caps('NO_DISPONIBLE'));
    when(
      () => gateway.recoverNativePayment(orderId: 17, idempotencyKey: _key),
    ).thenThrow(
      const AppException(
        type: AppErrorType.notFound,
        statusCode: 404,
        message: 'Intento no encontrado',
      ),
    );
    when(
      () => gateway.resolveNativePayment(
        orderId: 17,
        idempotencyKey: _key,
        financialContext: _ctx,
      ),
    ).thenAnswer(
      (_) async => FinancialResolutionResponse(
        contexto: _ctx,
        clave: _key,
        pedidoId: 17,
        importe: '99.00',
        moneda: 'MXN',
      ),
    );
    await mount(tester);
    await tester.tap(find.text('Verificar intento anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Intento anterior cerrado'), findsNothing);
    neverCharges();
  });
}
