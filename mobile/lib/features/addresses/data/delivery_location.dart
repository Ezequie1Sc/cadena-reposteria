import 'package:flutter/services.dart';

import '../domain/entities/delivery_point.dart';
import '../domain/entities/geo_address.dart';

/// Ubicación y geocodificación nativas (Android Geocoder / iOS CLGeocoder).
///
/// No registra coordenadas ni domicilios: los resultados solo viajan al
/// formulario que los solicitó.
abstract final class DeliveryLocation {
  static const _channel = MethodChannel('dulcegestion/delivery_location');

  static Future<({DeliveryPoint point, bool approximate, double? accuracy})>
      locate() async {
    final data = await _channel.invokeMapMethod<String, Object?>('getLocation');
    final point = DeliveryPoint.parse(
      '${data?['latitude']},${data?['longitude']}',
    );
    if (point == null) throw PlatformException(code: 'unavailable');
    final accuracy = data?['accuracy'];
    return (
      point: point,
      approximate: data?['approximate'] == true,
      accuracy: accuracy is num && accuracy >= 0 ? accuracy.toDouble() : null,
    );
  }

  /// Geocodificación inversa del punto; `null` si no hay cobertura.
  static Future<GeoAddress?> reverse(DeliveryPoint point) async {
    final rows = await _channel.invokeListMethod<dynamic>('reverse', {
      'lat': point.latitude,
      'lon': point.longitude,
    }).timeout(const Duration(seconds: 10));
    for (final row in rows ?? const []) {
      if (row is Map) {
        final address = GeoAddress.fromChannel(row);
        if (address.label.isNotEmpty || address.hasComponents) {
          return GeoAddress(
            label: address.label,
            // Se conserva el punto exacto elegido, no el del proveedor.
            point: point,
            street: address.street,
            number: address.number,
            neighborhood: address.neighborhood,
            locality: address.locality,
            municipality: address.municipality,
            state: address.state,
            postalCode: address.postalCode,
            countryCode: address.countryCode,
          );
        }
      }
    }
    return null;
  }

  /// Búsqueda de un domicilio escrito; solo resultados con coordenadas.
  static Future<List<GeoAddress>> search(String query) async {
    final rows = await _channel
        .invokeListMethod<dynamic>('search', query)
        .timeout(const Duration(seconds: 12));
    return [
      for (final row in rows ?? const [])
        if (row is Map)
          if (GeoAddress.fromChannel(row) case final address
              when address.point != null && address.label.isNotEmpty)
            address,
    ];
  }

  static Future<void> openSettings(String reason) =>
      _channel.invokeMethod<void>('openSettings', reason);

  static Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}
