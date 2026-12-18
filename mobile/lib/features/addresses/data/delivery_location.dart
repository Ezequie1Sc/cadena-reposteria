import 'package:flutter/services.dart';

import '../domain/entities/delivery_point.dart';

abstract final class DeliveryLocation {
  static const _channel = MethodChannel('dulcegestion/delivery_location');

  static Future<({DeliveryPoint point, bool approximate})> locate() async {
    final data = await _channel.invokeMapMethod<String, Object?>('getLocation');
    final point = DeliveryPoint.parse(
      '${data?['latitude']},${data?['longitude']}',
    );
    if (point == null) throw PlatformException(code: 'unavailable');
    return (point: point, approximate: data?['approximate'] == true);
  }

  static Future<void> openSettings(String reason) =>
      _channel.invokeMethod<void>('openSettings', reason);

  static Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}
