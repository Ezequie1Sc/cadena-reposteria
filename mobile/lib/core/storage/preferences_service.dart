import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias no sensibles: tema, sucursal seleccionada, carrito y favoritos locales aislados por cuenta.
class PreferencesService {
  PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const _keyThemeMode = 'dg_theme_mode';
  static const _keySelectedBranchId = 'dg_selected_branch_id';
  static const _keyOnboardingSeen = 'dg_onboarding_seen';

  String get themeMode => _prefs.getString(_keyThemeMode) ?? 'light';
  Future<bool> setThemeMode(String mode) =>
      _prefs.setString(_keyThemeMode, mode);

  int? get selectedBranchId => _prefs.getInt(_keySelectedBranchId);
  Future<bool> setSelectedBranchId(int branchId) =>
      _prefs.setInt(_keySelectedBranchId, branchId);

  bool get onboardingSeen => _prefs.getBool(_keyOnboardingSeen) ?? false;
  Future<bool> setOnboardingSeen(bool seen) =>
      _prefs.setBool(_keyOnboardingSeen, seen);

  String _userKey(int userId, String suffix) => 'dg_u_${userId}_$suffix';

  String? readUserJson(int userId, String suffix) =>
      _prefs.getString(_userKey(userId, suffix));

  Future<bool> writeUserJson(int userId, String suffix, String value) =>
      _prefs.setString(_userKey(userId, suffix), value);

  Future<bool> removeUserJson(int userId, String suffix) =>
      _prefs.remove(_userKey(userId, suffix));
}
