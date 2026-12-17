/// Interfaz preparada para futura integración de notificaciones push cuando el backend
/// soporte registro de dispositivos y envío remoto. No solicita permisos en V1.0.
abstract interface class PushNotificationService {
  bool get isSupportedByBackend;
  Future<void> initialize();
  Future<void> dispose();
}

class LocalOnlyPushNotificationService implements PushNotificationService {
  const LocalOnlyPushNotificationService();

  @override
  bool get isSupportedByBackend => false;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}
}
