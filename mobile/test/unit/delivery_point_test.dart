import 'package:dulcegestion_mobile/features/addresses/domain/entities/delivery_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Acepta coordenadas copiadas con espacios y signos', () {
    final point = DeliveryPoint.parse(' 19.4326, -99.1332 ');
    expect(point?.latitude, 19.4326);
    expect(point?.longitude, -99.1332);
  });

  test('Rechaza valores ausentes, no finitos o fuera del rango', () {
    for (final value in [
      '',
      '1',
      'NaN, 2',
      '2, Infinity',
      '91, 0',
      '0, -181',
    ]) {
      expect(DeliveryPoint.parse(value), isNull, reason: value);
    }
  });
}
