import 'delivery_point.dart';

/// Campos del formulario de domicilio que la geocodificación puede sugerir.
enum AddressField {
  street,
  exteriorNumber,
  neighborhood,
  municipality,
  state,
  postalCode,
}

/// Resultado estructurado de la geocodificación nativa (Geocoder / CLGeocoder).
///
/// Cada componente es exactamente el que devolvió la plataforma: los ausentes
/// quedan nulos y nunca se infieren (sin números exteriores, CP ni municipios
/// supuestos). La localidad se conserva aparte del municipio.
class GeoAddress {
  const GeoAddress({
    required this.label,
    this.point,
    this.street,
    this.number,
    this.neighborhood,
    this.locality,
    this.municipality,
    this.state,
    this.postalCode,
    this.countryCode,
  });

  final String label;
  final DeliveryPoint? point;
  final String? street;
  final String? number;
  final String? neighborhood;
  final String? locality;
  final String? municipality;
  final String? state;
  final String? postalCode;
  final String? countryCode;

  static String? _clean(Object? value) {
    if (value is! String) return null;
    final text = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty || text.toLowerCase() == 'unnamed road') return null;
    return text;
  }

  factory GeoAddress.fromChannel(Map<dynamic, dynamic> row) {
    final postal = _clean(row['postalCode']);
    return GeoAddress(
      label: _clean(row['label']) ?? '',
      point: DeliveryPoint.parse('${row['lat']},${row['lon']}'),
      street: _clean(row['street']),
      number: _clean(row['number']),
      neighborhood: _clean(row['neighborhood']),
      locality: _clean(row['locality']),
      municipality: _clean(row['municipality']),
      state: _clean(row['state']),
      // El backend exige cinco dígitos: otro formato no se propone.
      postalCode:
          postal != null && RegExp(r'^\d{5}$').hasMatch(postal) ? postal : null,
      countryCode: _clean(row['countryCode']),
    );
  }

  /// Valores sugeridos por campo; solo incluye los que la plataforma devolvió.
  Map<AddressField, String> get suggestions => {
        if (street != null) AddressField.street: street!,
        if (number != null) AddressField.exteriorNumber: number!,
        if (neighborhood != null) AddressField.neighborhood: neighborhood!,
        if (municipality != null) AddressField.municipality: municipality!,
        if (state != null) AddressField.state: state!,
        if (postalCode != null) AddressField.postalCode: postalCode!,
      };

  /// Línea principal legible: calle y número, o la etiqueta del proveedor.
  String get headline {
    final line = [street, number].whereType<String>().join(' ');
    final base = line.isEmpty ? label : line;
    return neighborhood == null || line.isEmpty ? base : '$base, $neighborhood';
  }

  /// Municipio (o localidad) y estado para la línea secundaria.
  String get area =>
      [municipality ?? locality, state].whereType<String>().toSet().join(', ');

  /// Hay datos postales suficientes para ayudar al formulario.
  bool get hasComponents => suggestions.isNotEmpty;
}

/// Decide qué campos rellenar con una sugerencia sin pisar correcciones.
///
/// Un campo se rellena cuando está vacío o cuando su valor actual proviene de
/// una sugerencia anterior que el usuario no modificó. Lo escrito a mano nunca
/// se sobrescribe en silencio.
Map<AddressField, String> mergeAddressSuggestions({
  required Map<AddressField, String> current,
  required Map<AddressField, String> suggestions,
  required Set<AddressField> editedByUser,
}) {
  final result = <AddressField, String>{};
  for (final entry in suggestions.entries) {
    final field = entry.key;
    final existing = current[field]?.trim() ?? '';
    if (editedByUser.contains(field) && existing.isNotEmpty) continue;
    if (existing == entry.value) continue;
    result[field] = entry.value;
  }
  return result;
}
