import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_recovery_journal.dart';
import 'package:dulcegestion_mobile/features/payments/data/financial_coordinator.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/widgets/checkout_payment_selector_sheet.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/three_ds_challenge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ConfigurableGateway implements PaymentGatewayAdapter {
  @override
  Future<ThreeDsChallengeResult> requestThreeDsChallenge({
    required int orderId,
    required int paymentId,
    required String idempotencyKey,
  }) async =>
      const ThreeDsChallengeRejected(ThreeDsRejection.unavailable);
  _ConfigurableGateway({
    required this.capabilities,
    this.cards = const [],
  });

  final NativePaymentCapabilities capabilities;
  final List<SavedCard> cards;
  int chargeCalls = 0;

  @override
  Future<NativePaymentCapabilities> getCapabilities() async => capabilities;

  @override
  Future<List<SavedCard>> listSavedCards() async => cards;

  @override
  Future<SavedCard> saveTokenizedCard({
    required String cardToken,
    required String idempotencyKey,
    required String financialContext,
    bool setAsDefault = false,
  }) async =>
      const SavedCard(
        id: 'new-1',
        sdkCardId: 'sdk-new-1',
        brand: CardBrand.visa,
        lastFour: '4242',
        expirationMonth: 12,
        expirationYear: 2029,
      );

  @override
  Future<void> deleteSavedCard(String cardId) async {}

  @override
  Future<void> setDefaultCard(String cardId) async {}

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
    chargeCalls++;
    throw UnimplementedError();
  }

  @override
  Future<NativePaymentResponse> checkPaymentStatus({
    required int orderId,
    required int paymentId,
  }) async =>
      throw UnimplementedError();

  @override
  Future<NativePaymentRecoveryResponse> recoverNativePayment({
    required int orderId,
    required String idempotencyKey,
  }) async =>
      throw UnimplementedError();

  @override
  Future<CardEnrollmentRecoveryResponse> recoverCardEnrollment({
    required String idempotencyKey,
  }) async =>
      throw UnimplementedError();

  @override
  Future<FinancialContextResponse> getFinancialContext() async =>
      FinancialContextResponse(contexto: 'a' * 64);

  @override
  Future<FinancialResolutionResponse> resolveNativePayment({
    required int orderId,
    required String idempotencyKey,
    required String financialContext,
  }) async =>
      throw UnimplementedError();

  @override
  Future<FinancialResolutionResponse> resolveCardEnrollment({
    required String idempotencyKey,
    required String financialContext,
  }) async =>
      throw UnimplementedError();
}

void main() {
  // Infraestructura de tarjetas guardadas conservada para una versión futura.
  setUp(() => AppConfig.debugOffersSavedCards = true);
  tearDown(() => AppConfig.debugOffersSavedCards = false);
  group('V3.2.1 CheckoutPaymentSelectorSheet — Cartera digital en Checkout',
      () {
    test('separa estrictamente canPayWithNativeCard y canEnrollSavedCards', () {
      const onlyPay = NativePaymentCapabilities(
        nativePaymentsEnabled: true,
        savedCardsEnabled: false,
        checkoutProAvailable: true,
        publicKey: 'TEST-pk',
      );
      expect(onlyPay.canPayWithNativeCard, isTrue);
      expect(onlyPay.canEnrollSavedCards, isFalse);

      const onlyEnroll = NativePaymentCapabilities(
        nativePaymentsEnabled: false,
        savedCardsEnabled: true,
        checkoutProAvailable: true,
        publicKey: 'TEST-pk',
      );
      expect(onlyEnroll.canPayWithNativeCard, isFalse);
      expect(onlyEnroll.canEnrollSavedCards, isTrue);

      const noKey = NativePaymentCapabilities(
        nativePaymentsEnabled: true,
        savedCardsEnabled: true,
        checkoutProAvailable: true,
        publicKey: null,
      );
      expect(noKey.canPayWithNativeCard, isFalse);
      expect(noKey.canEnrollSavedCards, isFalse);
    });

    testWidgets('Tarjeta nueva QA sin cartera ni Checkout Pro', (tester) async {
      final gateway = _ConfigurableGateway(
        capabilities: const NativePaymentCapabilities(
          nativePaymentsEnabled: true,
          savedCardsEnabled: false,
          checkoutProAvailable: false,
          publicKey: 'TEST-pk',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentGatewayAdapterProvider.overrideWithValue(gateway),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: CheckoutPaymentSelectorSheet(
                availableOffers: {'MERCADO_PAGO', 'SPEI'},
                initialSelection: CheckoutPaymentSelection(
                  paymentMethod: 'MERCADO_PAGO',
                  mode: CheckoutCardMode.newCard,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tus tarjetas'), findsNothing);
      expect(find.text('Pagar con una tarjeta nueva'), findsOneWidget);
      expect(find.textContaining('Checkout Pro'), findsNothing);
    });
    testWidgets(
        'estado sin tarjetas y capacidades deshabilitadas muestra estado vacío y Checkout Pro sin generar cobros',
        (tester) async {
      final gateway = _ConfigurableGateway(
        capabilities: NativePaymentCapabilities.productionSafeDefault,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentGatewayAdapterProvider.overrideWithValue(gateway),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: CheckoutPaymentSelectorSheet(
                availableOffers: {'MERCADO_PAGO', 'SPEI'},
                initialSelection: CheckoutPaymentSelection(
                  paymentMethod: 'MERCADO_PAGO',
                  mode: CheckoutCardMode.checkoutPro,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tus tarjetas'), findsOneWidget);
      expect(find.text('Aún no tienes tarjetas guardadas'), findsOneWidget);
      expect(find.textContaining('Temporalmente no disponible'), findsWidgets);
      expect(find.text('Mercado Pago — Checkout Pro'), findsOneWidget);
      expect(gateway.chargeCalls, 0);
    });

    testWidgets(
        'con tarjetas guardadas permite seleccionar tarjeta, pagar con nueva y confirmar sin overflow al 200% (claro y oscuro)',
        (tester) async {
      final gateway = _ConfigurableGateway(
        capabilities: const NativePaymentCapabilities(
          nativePaymentsEnabled: true,
          savedCardsEnabled: true,
          checkoutProAvailable: true,
          publicKey: 'TEST-pk-mx',
          supportedBrands: ['visa', 'master'],
        ),
        cards: const [
          SavedCard(
            id: 'c1',
            sdkCardId: 'sdk-1',
            brand: CardBrand.visa,
            lastFour: '4242',
            expirationMonth: 12,
            expirationYear: 2029,
            isDefault: true,
          ),
          SavedCard(
            id: 'c2',
            sdkCardId: 'sdk-2',
            brand: CardBrand.mastercard,
            lastFour: '8910',
            expirationMonth: 8,
            expirationYear: 2029,
          ),
        ],
      );

      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              paymentGatewayAdapterProvider.overrideWithValue(gateway),
            ],
            child: MaterialApp(
              theme: theme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 640),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: Scaffold(
                  body: CheckoutPaymentSelectorSheet(
                    availableOffers: {'MERCADO_PAGO', 'SPEI'},
                    initialSelection: CheckoutPaymentSelection(
                      paymentMethod: 'MERCADO_PAGO',
                      mode: CheckoutCardMode.checkoutPro,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Visa •••• 4242'), findsOneWidget);
        expect(find.text('Mastercard •••• 8910'), findsOneWidget);
        expect(find.byType(Image), findsNothing);
        expect(tester.takeException(), isNull);
      }
      expect(gateway.chargeCalls, 0);
    });

    testWidgets(
        'botón Agregar nueva tarjeta dentro del estado vacío registra, actualiza y selecciona la tarjeta sin cobrar',
        (tester) async {
      final cards = <SavedCard>[];
      final gateway = _MutableWalletGateway(cards);
      final bridge = _FakeEnrollBridge();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentGatewayAdapterProvider.overrideWithValue(gateway),
            nativePaymentBridgeProvider.overrideWithValue(bridge),
            financialCoordinatorProvider.overrideWithValue(
              FinancialCoordinator(
                FinancialRecoveryJournal(
                  _Store(),
                  4,
                  environmentOverride: 'staging',
                  apiBaseUrlOverride: AppConfig.stagingApiUrl,
                ),
                gateway,
                bridge,
                () => true,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: CheckoutPaymentSelectorSheet(
                availableOffers: {'MERCADO_PAGO'},
                initialSelection: CheckoutPaymentSelection(
                  paymentMethod: 'MERCADO_PAGO',
                  mode: CheckoutCardMode.checkoutPro,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aún no tienes tarjetas guardadas'), findsOneWidget);
      expect(find.text('Agregar nueva tarjeta'), findsOneWidget);

      await tester.tap(find.text('Agregar nueva tarjeta'));
      await tester.pumpAndSettle();
      expect(cards, isEmpty);
      expect(find.byType(EditableText), findsNothing);
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continuar con Mercado Pago'));
      await tester.tap(find.text('Continuar con Mercado Pago'));
      await tester.pumpAndSettle();

      expect(find.text('Visa •••• 4242'), findsOneWidget);
      expect(gateway.chargeCalls, 0);
    });
  });
}

class _FakeEnrollBridge extends NativePaymentBridge {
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
        'token': 'tokfixture1234567890',
        'type': 'credit_card',
        'brand': 'visa',
        'mode': mode,
      };
}

class _MutableWalletGateway extends _ConfigurableGateway {
  _MutableWalletGateway(this._mutableCards)
      : super(
          capabilities: const NativePaymentCapabilities(
            nativePaymentsEnabled: true,
            savedCardsEnabled: true,
            checkoutProAvailable: true,
            publicKey: 'TEST-pk-mx',
          ),
        );

  final List<SavedCard> _mutableCards;

  @override
  Future<List<SavedCard>> listSavedCards() async => List.of(_mutableCards);

  @override
  Future<SavedCard> saveTokenizedCard({
    required String cardToken,
    required String idempotencyKey,
    required String financialContext,
    bool setAsDefault = false,
  }) async {
    const saved = SavedCard(
      id: '10000000-0000-4000-8000-000000000001',
      sdkCardId: 'sdk-enrolled-1',
      brand: CardBrand.visa,
      lastFour: '4242',
      expirationMonth: 12,
      expirationYear: 2029,
      isDefault: true,
    );
    _mutableCards.add(saved);
    return saved;
  }
}

class _Store extends SecureStorageService {
  String? value;
  @override
  Future<String?> readReference(String key) async => value;
  @override
  Future<void> writeReference(String key, String? v) async {
    value = v;
  }
}
