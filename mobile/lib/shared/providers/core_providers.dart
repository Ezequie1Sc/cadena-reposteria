import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/network/dio_client.dart';
import '../../core/security/idempotency_manager.dart';
import '../../core/services/push_notification_service.dart';
import '../../core/storage/preferences_service.dart';
import '../../core/storage/secure_storage_service.dart';
import '../../features/auth/domain/services/external_auth_contract.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider debe inicializarse en bootstrap.dart',
  );
});

final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  return PreferencesService(ref.watch(sharedPreferencesProvider));
});

final secureStorageServiceProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService();
});

final idempotencyManagerProvider = Provider<IdempotencyManager>((ref) {
  return IdempotencyManager(
    secureStorage: ref.watch(secureStorageServiceProvider),
  );
});

final pushNotificationServiceProvider =
    Provider<PushNotificationService>((ref) {
  return const LocalOnlyPushNotificationService();
});

final tokenRefreshAdapterProvider = Provider<TokenRefreshAdapter>((ref) {
  return ApiTokenRefreshAdapter(
    secureStorage: ref.watch(secureStorageServiceProvider),
  );
});

/// Emisor de eventos cuando el backend responde 401 por sesión expirada o revocada.
final sessionExpiredEventsProvider = Provider<SessionExpiredEvents>((ref) {
  final events = SessionExpiredEvents();
  ref.onDispose(events.dispose);
  return events;
});

class SessionExpiredEvents {
  final _controller = StreamController<void>.broadcast();

  Stream<void> get stream => _controller.stream;

  void notify() {
    if (!_controller.isClosed) _controller.add(null);
  }

  void dispose() => unawaited(_controller.close());
}

final dioClientProvider = Provider<DioClient>((ref) {
  final storage = ref.watch(secureStorageServiceProvider);
  final events = ref.watch(sessionExpiredEventsProvider);
  final refreshAdapter = ref.watch(tokenRefreshAdapterProvider);
  final client = DioClient(
    secureStorage: storage,
    onSessionExpired: events.notify,
    tokenRefreshAdapter: refreshAdapter,
  );
  ref.onDispose(() => client.instance.close(force: true));
  return client;
});

/// Controlador persistente de tema (claro predeterminado, oscuro o sistema).
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final saved = ref.watch(preferencesServiceProvider).themeMode;
    return _decode(saved);
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    await ref.read(preferencesServiceProvider).setThemeMode(_encode(mode));
  }

  static ThemeMode _decode(String value) {
    switch (value) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.light;
    }
  }

  static String _encode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
      case ThemeMode.light:
        return 'light';
    }
  }
}
