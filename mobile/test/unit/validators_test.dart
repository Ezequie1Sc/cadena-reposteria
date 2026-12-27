import 'package:dulcegestion_mobile/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppValidators (reglas reales FastAPI V3.2)', () {
    test('exige entre 8 y 128 caracteres y rechaza contraseñas comunes', () {
      expect(AppValidators.newPasswordMinLength, 8);
      expect(AppValidators.newPassword('corta12'), isNotNull);
      expect(AppValidators.newPassword('a' * 129), isNotNull);
      expect(AppValidators.newPassword('12345678'), isNotNull);
      expect(AppValidators.newPassword('123456789012'), isNotNull);
      expect(AppValidators.newPassword('password1'), isNotNull);
      expect(AppValidators.newPassword('aaaaaaaa'), isNotNull);
      // Sin requisitos de mayúsculas, números o símbolos.
      expect(AppValidators.newPassword('gatoazul'), isNull);
      expect(AppValidators.newPassword('mi pastel'), isNull);
      expect(AppValidators.newPassword('password12345678'), isNotNull);
      expect(AppValidators.newPassword('aaaaaaaaaaaaaaaa'), isNotNull);
      expect(AppValidators.newPassword('MiFraseSeguraDulce2026!'), isNull);
    });

    test('valida correo y código postal de 5 dígitos', () {
      expect(AppValidators.email('cliente@dulcegestion.mx'), isNull);
      expect(AppValidators.email('invalido'), isNotNull);
      expect(AppValidators.postalCode('24900'), isNull);
      expect(AppValidators.postalCode('2490'), isNotNull);
    });
  });
}
