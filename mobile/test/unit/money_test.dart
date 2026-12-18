import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money (aritmética entera en centavos)', () {
    test('parsea decimales del backend sin pérdida de precisión', () {
      expect(Money.parse('450.00').centavos, 45000);
      expect(Money.parse('19.99').centavos, 1999);
      expect(Money.parse('0.10').centavos, 10);
      expect(Money.parse('1250.5').centavos, 125050);
    });

    test('evita errores de punto flotante en suma y multiplicación', () {
      final a = Money.parse('0.10');
      final b = Money.parse('0.20');
      expect((a + b).toApiDecimal(), '0.30');
      expect(Money.parse('19.99').multiply(3).toApiDecimal(), '59.97');
    });
  });
}
