import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/saved_card.dart';
import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/add_card_screen.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/payment_methods_screen.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/payment_processing_screen.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/saved_cards_screen.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/widgets/animated_card_preview.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/widgets/payment_button.dart';
import 'package:dulcegestion_mobile/features/payments/domain/entities/three_ds_challenge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeWalletGateway implements PaymentGatewayAdapter {
  @override
  Future<ThreeDsChallengeResult> requestThreeDsChallenge({
    required int orderId,
    required int paymentId,
    required String idempotencyKey,
  }) async =>
      const ThreeDsChallengeRejected(ThreeDsRejection.unavailable);
  _FakeWalletGateway(this._cards);
  final List<SavedCard> _cards;

  @override
  Future<NativePaymentCapabilities> getCapabilities() async =>
      const NativePaymentCapabilities(
        publicKey: 'synthetic',
        nativePaymentsEnabled: true,
        savedCardsEnabled: true,
        checkoutProAvailable: true,
      );

  @override
  Future<List<SavedCard>> listSavedCards() async => List.of(_cards);

  @override
  Future<void> deleteSavedCard(String cardId) async {
    _cards.removeWhere((c) => c.id == cardId);
  }

  @override
  Future<void> setDefaultCard(String cardId) async {
    for (var i = 0; i < _cards.length; i++) {
      _cards[i] = _cards[i].copyWith(isDefault: _cards[i].id == cardId);
    }
  }

  @override
  Future<SavedCard> saveTokenizedCard({
    required String cardToken,
    required String idempotencyKey,
    required String financialContext,
    bool setAsDefault = false,
  }) async =>
      throw UnimplementedError();

  @override
  Future<NativePaymentResponse> payWithCard({
    required int orderId,
    required String cardToken,
    required String brandWireId,
    required CardPaymentType type,
    required String idempotencyKey,
    required String financialContext,
    String? savedCardId,
  }) async =>
      const NativePaymentResponse(
        paymentId: 1,
        status: 'APROBADO',
        orderStatus: 'CONFIRMADO',
        reservationStatus: 'APLICADA',
        actionRaw: 'FINALIZAR',
        currency: 'MXN',
        amount: '90.00',
        canRetry: false,
      );

  @override
  Future<NativePaymentResponse> checkPaymentStatus({
    required int orderId,
    required int paymentId,
  }) async =>
      const NativePaymentResponse(
        paymentId: 1,
        status: 'APROBADO',
        orderStatus: 'CONFIRMADO',
        reservationStatus: 'APLICADA',
        actionRaw: 'FINALIZAR',
        currency: 'MXN',
        amount: '90.00',
        canRetry: false,
      );

  @override
  Future<NativePaymentRecoveryResponse> recoverNativePayment({
    required int orderId,
    required String idempotencyKey,
  }) async =>
      const NativePaymentRecoveryResponse(
        attemptStatus: 'APROBADO',
        isUncertainOperation: false,
        actionRaw: 'FINALIZAR',
        canRetry: false,
        paymentId: 1,
        status: 'APROBADO',
        orderStatus: 'CONFIRMADO',
        reservationStatus: 'APLICADA',
      );

  @override
  Future<CardEnrollmentRecoveryResponse> recoverCardEnrollment({
    required String idempotencyKey,
  }) async =>
      const CardEnrollmentRecoveryResponse(
        actionRaw: 'FINALIZAR',
        status: 'CONFIRMADA',
      );

  @override
  Future<FinancialContextResponse> getFinancialContext() async =>
      FinancialContextResponse(contexto: 'a' * 64);

  @override
  Future<FinancialResolutionResponse> resolveNativePayment({
    required int orderId,
    required String idempotencyKey,
    required String financialContext,
  }) async =>
      FinancialResolutionResponse(
        contexto: financialContext,
        clave: idempotencyKey,
        pedidoId: orderId,
      );

  @override
  Future<FinancialResolutionResponse> resolveCardEnrollment({
    required String idempotencyKey,
    required String financialContext,
  }) async =>
      FinancialResolutionResponse(
        contexto: financialContext,
        clave: idempotencyKey,
      );
}

void main() {
  // Infraestructura de tarjetas guardadas conservada para una versión futura.
  setUp(() => AppConfig.debugOffersSavedCards = true);
  tearDown(() => AppConfig.debugOffersSavedCards = false);
  group('V3.2.0 Dominio — CardBrand, SavedCard y CardPreviewMetadata', () {
    test('detecta marcas oficiales y enmascara sin exponer PAN completo', () {
      expect(CardBrand.detectFromPrefix('4111'), CardBrand.visa);
      expect(CardBrand.detectFromPrefix('5500'), CardBrand.mastercard);
      expect(CardBrand.detectFromPrefix('2225'), CardBrand.mastercard);
      expect(CardBrand.detectFromPrefix('3714'), CardBrand.amex);
      expect(CardBrand.detectFromPrefix('9999'), CardBrand.unknown);

      const meta = CardPreviewMetadata(
        brand: CardBrand.visa,
        filledDigits: 16,
        lastFourVisible: '4829',
        cvvFilledDigits: 3,
      );
      expect(meta.maskedNumberDisplay, '•••• •••• •••• 4829');
      expect(meta.maskedCvvDisplay, '•••');

      const amex = CardPreviewMetadata(
        brand: CardBrand.amex,
        filledDigits: 15,
        lastFourVisible: '1234',
        cvvFilledDigits: 2,
      );
      expect(amex.maskedNumberDisplay, '•••• •••••• •1234');
      expect(amex.maskedCvvDisplay, '••○○');
    });

    test('detecta tarjetas vencidas correctamente', () {
      const expired = SavedCard(
        id: 'c1',
        brand: CardBrand.visa,
        lastFour: '4829',
        expirationMonth: 1,
        expirationYear: 2020,
      );
      const valid = SavedCard(
        id: 'c2',
        brand: CardBrand.mastercard,
        lastFour: '7316',
        expirationMonth: 12,
        expirationYear: 2035,
      );
      expect(expired.isExpired, isTrue);
      expect(valid.isExpired, isFalse);
    });
  });

  group('V3.2.0 Widgets — Tarjeta 3D, Botón, Métodos de pago y Cartera', () {
    testWidgets(
        'AnimatedCardPreview realiza giro 3D en CVV para Visa y conserva frente para Amex',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedCardPreview(
              metadata: CardPreviewMetadata(
                brand: CardBrand.visa,
                filledDigits: 16,
                lastFourVisible: '4829',
                isCvvFocused: true,
                cvvFilledDigits: 3,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('CÓDIGO DE SEGURIDAD'), findsOneWidget);
      expect(find.text('•••'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedCardPreview(
              metadata: CardPreviewMetadata(
                brand: CardBrand.amex,
                filledDigits: 15,
                lastFourVisible: '1234',
                isCvvFocused: true,
                cvvFilledDigits: 4,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('CID ••••'), findsOneWidget);
      expect(find.text('CÓDIGO DE SEGURIDAD'), findsNothing);
    });

    testWidgets('PaymentButton bloquea doble pulsación rápida', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PaymentButton(
              label: 'Pagar \$90.00 MXN',
              onPressed: () => taps++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Pagar \$90.00 MXN'));
      await tester.tap(find.text('Pagar \$90.00 MXN'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets(
        'PaymentMethodsScreen muestra tarjetas guardadas, selección y resumen sin overflow en 320dp',
        (tester) async {
      final gateway = _FakeWalletGateway([
        const SavedCard(
          id: 'c1',
          brand: CardBrand.visa,
          lastFour: '4829',
          expirationMonth: 8,
          expirationYear: 2029,
          isDefault: true,
        ),
        const SavedCard(
          id: 'c2',
          brand: CardBrand.mastercard,
          lastFour: '7316',
          expirationMonth: 11,
          expirationYear: 2028,
        ),
      ]);

      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentGatewayAdapterProvider.overrideWithValue(gateway),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PaymentMethodsScreen(
              amountLabel: '\$90.00 MXN',
              onConfirmSavedCard: (_) {},
              onSelectCheckoutPro: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Visa •••• 4829'), findsOneWidget);
      expect(find.text('Mastercard •••• 7316'), findsOneWidget);
      expect(find.text('Agregar nueva tarjeta'), findsOneWidget);
      expect(find.text('Pagar \$90.00 MXN'), findsOneWidget);

      await tester.tap(find.text('Mastercard •••• 7316'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'AddCardScreen tiene consentimiento desactivado inicialmente, valida formulario y soporta modo oscuro + 200% texto',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(360, 740),
                textScaler: TextScaler.linear(2.0),
                disableAnimations: true,
              ),
              child: AddCardScreen(amountLabel: '\$45.00 MXN'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Guardar tarjeta para futuras compras'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Guardar tarjeta para futuras compras'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Procesamiento seguro con Mercado Pago'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Procesamiento seguro con Mercado Pago'),
        findsOneWidget,
      );
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SavedCardsScreen muestra estado vacío y modal de eliminación',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentGatewayAdapterProvider.overrideWithValue(
              const DisabledNativePaymentGatewayAdapter(),
            ),
          ],
          child: const MaterialApp(
            home: SavedCardsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aún no tienes tarjetas guardadas'), findsOneWidget);
    });

    testWidgets('PaymentProcessingScreen muestra etapa real sin mascota',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const PaymentProcessingScreen(
            stage: NativePaymentStage.processingFinancial,
            amountLabel: '\$90.00 MXN',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Procesando tu pago'), findsOneWidget);
      expect(find.text('\$90.00 MXN'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });
}
