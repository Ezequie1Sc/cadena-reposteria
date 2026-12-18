import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/payment_visual.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mercado Pago Checkout Pro y pantallas transaccionales V3.1.0', () {
    test('authorizedUrl acepta solo autoridades exactas V3.5.1', () {
      for (final valid in [
        'https://www.mercadopago.com.mx/checkout/v1/redirect?pref_id=123',
        'https://www.mercadopago.com/checkout/v1/redirect?pref_id=123',
      ]) {
        expect(HostedAttempt.authorizedUrl(valid), isNotNull, reason: valid);
      }

      for (final invalid in [
        '',
        'https://mercadopago.com.mx/checkout/v1/redirect?pref_id=123',
        'https://sandbox.mercadopago.com.mx/checkout/v1/redirect?pref_id=123',
        'https://sandbox.mercadopago.com/checkout/v1/redirect?pref_id=123',
        'http://www.mercadopago.com.mx/checkout/v1/redirect',
        'https://www.mercadopago.com.mx.evil.com/checkout/v1/redirect',
        'https://evil.com/mercadopago.com.mx/pay',
        'https://user@www.mercadopago.com.mx/checkout/v1/redirect',
        'https://www.mercadopago.com.mx:8443/checkout/v1/redirect',
      ]) {
        expect(HostedAttempt.authorizedUrl(invalid), isNull, reason: invalid);
      }
    });

    test('HostedAttempt.open reporta fallo real cuando no existe navegador',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('dulcegestion/checkout');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(
          code: 'no_browser',
          message: 'No hay navegador compatible.',
        );
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final attempt = HostedAttempt(
        42,
        'PENDIENTE',
        'PENDIENTE',
        DateTime.now().toUtc().add(const Duration(minutes: 20)),
        HostedAttempt.authorizedUrl(
          'https://www.mercadopago.com.mx/checkout/v1/redirect?pref_id=1',
        ),
      );
      final result = await attempt.open(channel: channel);
      expect(result.launched, isFalse);
      expect(result.errorCode, 'no_browser');
    });

    testWidgets(
        'Ninguna pantalla transaccional de pago renderiza mascota (Image.asset)',
        (tester) async {
      for (final state in FinancialState.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: PaymentVisual(
              state: state,
              title: 'Estado ${state.name}',
              message: 'Mensaje descriptivo de ${state.name}',
              amountLabel: '\$548.00 MXN',
              orderReference: 'PED-1234',
              actions: const [],
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byType(Image),
          findsNothing,
          reason: 'La pantalla de estado $state no debe mostrar mascota.',
        );
      }
    });

    test('Solo APROBADO + APROBADO produce FinancialState.approved', () {
      for (final pair in [
        ('PENDIENTE', 'PENDIENTE'),
        ('EN_PROCESO', 'EN_PROCESO'),
        ('APROBADO', 'PENDIENTE'),
        ('PENDIENTE', 'APROBADO'),
        ('RECHAZADO', 'RECHAZADO'),
        ('CANCELADO', 'CANCELADO'),
        ('VENCIDO', 'VENCIDO'),
      ]) {
        final attempt = HostedAttempt(
          1,
          pair.$1,
          pair.$2,
          DateTime.utc(2030),
          null,
        );
        expect(attempt.state, isNot(FinancialState.approved));
      }

      final approved = HostedAttempt(
        1,
        'APROBADO',
        'APROBADO',
        DateTime.utc(2030),
        null,
        action: 'FINALIZAR',
        orderStatus: 'CONFIRMADO',
        reservationStatus: 'APLICADA',
      );
      expect(
        HostedAttempt(1, 'APROBADO', 'APROBADO', DateTime.utc(2030), null)
            .state,
        FinancialState.unconfirmed,
      );
      expect(approved.state, FinancialState.approved);
    });
  });
}
