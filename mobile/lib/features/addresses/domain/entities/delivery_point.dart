class DeliveryPoint {
  const DeliveryPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  static DeliveryPoint? parse(String input) {
    final parts = input.split(',');
    if (parts.length != 2) return null;
    final latitude = double.tryParse(parts.first.trim());
    final longitude = double.tryParse(parts.last.trim());
    if (latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return null;
    }
    return DeliveryPoint(latitude, longitude);
  }
}
