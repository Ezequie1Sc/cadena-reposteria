import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/widgets/password_strength_meter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PasswordStrength level(String p, {List<String> context = const []}) =>
      PasswordStrengthEstimator.estimate(p, minLength: 8, context: context);

  test('Clasifica contraseñas por longitud, variedad y patrones', () {
    expect(level('aaaaaaaa'), PasswordStrength.veryWeak);
    expect(level('12345678'), PasswordStrength.veryWeak);
    expect(level('password1'), PasswordStrength.veryWeak);
    expect(level('qwerty2024'), PasswordStrength.veryWeak);
    expect(level('gatoazul7'), PasswordStrength.weak);
    expect(level('gatoAzul-7'), PasswordStrength.good);
    expect(level('Mango-Lluvia-42'), PasswordStrength.strong);
    expect(
      level('tren lento sobre el río de miel'),
      PasswordStrength.strong,
    );
  });

  test('Penaliza datos personales y longitud inferior al mínimo', () {
    expect(
      level('MarianaLopez#7', context: ['mariana']).index,
      lessThan(level('KestrelPlomo#7').index),
    );
    expect(
      PasswordStrengthEstimator.estimate('Ab#9xQ!', minLength: 8).index,
      lessThanOrEqualTo(PasswordStrength.weak.index),
    );
  });

  testWidgets('Aparece al escribir y muestra el nivel', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: PasswordStrengthMeter(controller: ctrl, minLength: 8),
        ),
      ),
    );
    expect(find.text('Seguridad de contraseña'), findsNothing);

    ctrl.text = '12345678';
    await tester.pumpAndSettle();
    expect(find.text('Muy débil'), findsOneWidget);

    ctrl.text = 'tren lento sobre el río de miel';
    await tester.pumpAndSettle();
    expect(find.text('Muy segura'), findsOneWidget);

    ctrl.clear();
    await tester.pumpAndSettle();
    expect(find.text('Seguridad de contraseña'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
