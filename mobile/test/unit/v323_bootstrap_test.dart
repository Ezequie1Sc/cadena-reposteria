import 'package:dulcegestion_mobile/bootstrap.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/features/payments/domain/services/payment_gateway_adapter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('dulcegestion/native_payment');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  testWidgets(
      'La variante opuesta bloquea bootstrap antes de inicializar servicios',
      (tester) async {
    final qa = !AppConfig.isStaging;
    final flavor = qa ? 'staging' : 'production';
    final id = qa ? AppConfig.stagingAppId : AppConfig.productionAppId;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return {
        'flavor': flavor,
        'flavorEnv': flavor,
        'packageName': id,
        'applicationId': id,
        'authorizedApiUrl':
            qa ? AppConfig.stagingApiUrl : AppConfig.productionApiUrl,
      };
    });
    await bootstrap();
    await tester.pumpAndSettle();
    expect(calls, ['getEnvironmentInfo']);
    expect(find.textContaining('Configuración inválida'), findsOneWidget);
    if (AppConfig.isStaging) expect(AppConfig.supportsGoogleSignIn, isFalse);
  });
  test('Canal de captura sin PAN ni CVV y sin marca predeterminada', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'launchSecureCardCapture');
      expect(
        (call.arguments as Map).keys,
        unorderedEquals(
          ['publicKey', 'mode', 'amountLabel', 'sdkCardId', 'lastFour'],
        ),
      );
      return {'token': 'syntheticTokenFixture', 'mode': 'new_card_payment'};
    });
    final result = await const NativePaymentBridge().launchSecureCardCapture(
      publicKey: 'fixture',
      mode: 'new_card_payment',
    );
    expect(result?['brand'], isEmpty);
    expect(result?['type'], isEmpty);
  });
}
