import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';

/// Representación exacta en centavos enteros (MXN) para evitar errores de coma flotante.
class Money extends Equatable implements Comparable<Money> {
  const Money.fromCentavos(this.centavos);

  static const Money zero = Money.fromCentavos(0);

  final int centavos;

  factory Money.parse(dynamic raw) {
    if (raw == null) return Money.zero;
    if (raw is Money) return raw;
    if (raw is int) return Money.fromCentavos(raw * 100);

    final text = raw.toString().trim().replaceAll(',', '');
    if (text.isEmpty) return Money.zero;

    final negative = text.startsWith('-');
    final unsigned = negative ? text.substring(1) : text;
    final parts = unsigned.split('.');
    final whole = int.tryParse(parts[0]) ?? 0;
    var fraction = 0;
    if (parts.length > 1) {
      final fracStr = parts[1].padRight(2, '0').substring(0, 2);
      fraction = int.tryParse(fracStr) ?? 0;
    }
    final total = whole * 100 + fraction;
    return Money.fromCentavos(negative ? -total : total);
  }

  Money operator +(Money other) =>
      Money.fromCentavos(centavos + other.centavos);
  Money operator -(Money other) =>
      Money.fromCentavos(centavos - other.centavos);
  Money multiply(int quantity) => Money.fromCentavos(centavos * quantity);

  bool get isZero => centavos == 0;
  bool get isPositive => centavos > 0;

  /// Formato decimal exacto requerido por el backend (ej. "450.00").
  String toApiDecimal() {
    final sign = centavos < 0 ? '-' : '';
    final abs = centavos.abs();
    final whole = abs ~/ 100;
    final rem = (abs % 100).toString().padLeft(2, '0');
    return '$sign$whole.$rem';
  }

  /// Formato visual es-MX (ej. "$450.00" o "$450.00 MXN").
  String format({bool includeCurrencyCode = false}) {
    final formatter = NumberFormat.currency(
      locale: 'es_MX',
      symbol: r'$',
      decimalDigits: 2,
    );
    final base = formatter.format(centavos / 100.0);
    return includeCurrencyCode ? '$base MXN' : base;
  }

  @override
  int compareTo(Money other) => centavos.compareTo(other.centavos);

  @override
  List<Object?> get props => [centavos];

  @override
  String toString() => format();
}
