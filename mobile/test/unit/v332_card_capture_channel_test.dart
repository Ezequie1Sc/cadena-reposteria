import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contrato del canal nativo de captura: un formulario que no llega a abrirse
/// no puede confundirse con una cancelación del usuario.
void main() {
  const channel = MethodChannel('dulcegestion/native_payment');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<Map<String, String>?> launch() => const NativePaymentBridge()
      .launchSecureCardCapture(publicKey: 'TEST-pk', mode: 'new_card_payment');

  void reply(Object Function(MethodCall) answer) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        final r = answer(call);
        if (r is PlatformException) throw r;
        return r;
      });

  test('Formulario no disponible: excepción propia, no cancelación', () async {
    reply((_) => PlatformException(code: 'capture_unavailable'));
    await expectLater(
      launch(),
      throwsA(isA<CardCaptureUnavailableException>()),
    );
  });

  test('Cancelación del usuario: sin resultado y sin excepción', () async {
    reply((_) => PlatformException(code: 'cancelled'));
    expect(await launch(), isNull);
  });

  test('Token vacío del SDK: sin resultado', () async {
    reply((_) => PlatformException(code: 'empty_token'));
    expect(await launch(), isNull);
  });

  test('Captura correcta: solo token, marca, tipo y modo', () async {
    reply((call) {
      expect(call.method, 'launchSecureCardCapture');
      expect(
        (call.arguments as Map).keys.toSet(),
        {'publicKey', 'mode', 'amountLabel', 'sdkCardId', 'lastFour'},
      );
      return {
        'token': 'syntheticToken123456',
        'brand': 'visa',
        'type': 'credit_card',
        'mode': 'new_card_payment',
      };
    });
    expect(await launch(), {
      'token': 'syntheticToken123456',
      'brand': 'visa',
      'type': 'credit_card',
      'mode': 'new_card_payment',
    });
  });
}
