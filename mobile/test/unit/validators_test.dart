import 'package:dulcegestion_mobile/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppValidators (reglas reales FastAPI V3.2)', () {
    test('exige entre 15 y 128 caracteres y rechaza contraseñas comunes', () {
      expect(AppValidators.newPassword('corta123'), isNotNull);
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
