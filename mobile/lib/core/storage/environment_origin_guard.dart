import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'secure_storage_service.dart';

/// Falla de aislamiento: el arranque debe bloquearse.
class EnvironmentOriginException implements Exception {
  const EnvironmentOriginException(this.reason);
  final String reason;
  @override
  String toString() => 'EnvironmentOriginException($reason)';
}

/// Aísla los datos locales por ambiente antes de crear clientes HTTP,
/// interceptores, autenticación o recuperación financiera.
///
/// `com.dulcegestion.mobile` puede compilarse como `production` o `demo`
/// sobre la misma instalación. Las claves de sesión, operaciones pendientes
/// heredadas, sucursal y datos por cuenta (`dg_u_*`) no llevan ambiente en
/// su nombre; si el origen guardado no coincide, se eliminan antes de que
/// cualquier componente pueda leerlas.
///
/// Se conservan:
/// - Preferencias visuales sin datos comerciales (tema, onboarding).
/// - Registros financieros ya aislados por ambiente o URL en su propia clave
///   (`purchase.v3/v4.<url>.*`, `spei.<url>.*`, diario de recuperación).
///   El ambiente nuevo no puede leerlos y siguen disponibles si se vuelve
///   al ambiente original.
class EnvironmentOriginGuard {
  const EnvironmentOriginGuard({
    required this.secure,
    required this.prefs,
    this.env = AppConfig.envName,
    this.apiBaseUrl = AppConfig.apiBaseUrl,
  });

  static const markerKey = 'dg_env_origin';
  static const preservedPrefs = {'dg_theme_mode', 'dg_onboarding_seen'};
  static const _scopedPrefs = {'dg_selected_branch_id'};
  static const _scopedPrefPrefix = 'dg_u_';

  final SecureStorageService secure;
  final SharedPreferences prefs;
  final String env;
  final String apiBaseUrl;

  String get _expected => '$env|$apiBaseUrl';

  /// Devuelve `true` si hubo transición (datos de otro origen eliminados).
  Future<bool> ensure() async {
    if (!AppConfig.validateEnvironment(
      envOverride: env,
      urlOverride: apiBaseUrl,
    ).isValid) {
      throw const EnvironmentOriginException('Ambiente no autorizado');
    }
    final String? marker;
    try {
      marker = await secure.readReference(markerKey);
    } catch (_) {
      throw const EnvironmentOriginException('Marcador ilegible');
    }
    if (marker == _expected) return false;

    // El package QA solo ha existido contra Staging: una instalación previa
    // al marcador pertenece al mismo origen y se adopta sin cerrar sesión.
    final adopt = marker == null && env == 'staging';
    try {
      if (!adopt) await _clearForeignData();
      await secure.writeReference(markerKey, _expected);
      if (await secure.readReference(markerKey) != _expected) {
        throw const EnvironmentOriginException('Marcador no persistido');
      }
    } on EnvironmentOriginException {
      rethrow;
    } catch (_) {
      throw const EnvironmentOriginException('Transición incompleta');
    }
    return !adopt;
  }

  Future<void> _clearForeignData() async {
    // Primero se invalida el marcador: si la limpieza se interrumpe, el
    // siguiente arranque vuelve a limpiar en lugar de confiar en datos mixtos.
    await secure.writeReference(markerKey, null);
    await secure.clearAllPrivateData();
    for (final key in prefs.getKeys().toList()) {
      if (_scopedPrefs.contains(key) || key.startsWith(_scopedPrefPrefix)) {
        if (!await prefs.remove(key)) {
          throw const EnvironmentOriginException('Preferencia no eliminada');
        }
      }
    }
    final leftovers = await Future.wait([
      secure.readAccessToken(),
      secure.readRefreshToken(),
      secure.readSessionId(),
      secure.readPendingCheckoutJson(),
      secure.readPendingPaymentJson(),
    ]);
    if (leftovers.any((v) => v != null) ||
        prefs.getKeys().any(
              (k) =>
                  _scopedPrefs.contains(k) || k.startsWith(_scopedPrefPrefix),
            )) {
      throw const EnvironmentOriginException('Limpieza no verificada');
    }
  }
}
