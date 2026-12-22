import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/storage/environment_origin_guard.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prod = 'production|${AppConfig.productionApiUrl}';
const _demo = 'demo|${AppConfig.stagingApiUrl}';
const _qa = 'staging|${AppConfig.stagingApiUrl}';
const _prodPurchase =
    'purchase.v4.https%3A%2F%2Fcadena-reposteria.onrender.com.7';

class _FailingStorage extends SecureStorageService {
  @override
  Future<String?> readReference(String key) async => throw Exception('io');
}

class _StickyStorage extends SecureStorageService {
  // Simula un almacenamiento que no elimina los tokens.
  @override
  Future<String?> readAccessToken() async => 'stale';
}

Future<SharedPreferences> _prefs(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Future<void> _seedSession(SecureStorageService s, {String? marker}) async {
  if (marker != null) {
    await s.writeReference(EnvironmentOriginGuard.markerKey, marker);
  }
  await s.saveAccessToken('access');
  await s.saveRefreshToken('refresh');
  await s.saveSessionId('sid');
  await s.savePendingCheckoutJson('{"op":1}');
  await s.savePendingPaymentJson('{"op":2}');
  await s.writeReference(_prodPurchase, '{"pago":9}');
}

const _commercialPrefs = <String, Object>{
  'dg_theme_mode': 'dark',
  'dg_onboarding_seen': true,
  'dg_selected_branch_id': 3,
  'dg_u_7_cart': '[{"producto":1}]',
  'dg_u_7_favorites': '[1]',
};

EnvironmentOriginGuard _guard(
  SecureStorageService s,
  SharedPreferences p,
  String env,
) =>
    EnvironmentOriginGuard(
      secure: s,
      prefs: p,
      env: env,
      apiBaseUrl: env == 'production'
          ? AppConfig.productionApiUrl
          : AppConfig.stagingApiUrl,
    );

Future<void> _expectCleared(SecureStorageService s, SharedPreferences p) async {
  expect(await s.readAccessToken(), isNull);
  expect(await s.readRefreshToken(), isNull);
  expect(await s.readSessionId(), isNull);
  expect(await s.readPendingCheckoutJson(), isNull);
  expect(await s.readPendingPaymentJson(), isNull);
  expect(p.getInt('dg_selected_branch_id'), isNull);
  expect(p.getKeys().where((k) => k.startsWith('dg_u_')), isEmpty);
  // Preferencias visuales y registros financieros aislados se conservan.
  expect(p.getString('dg_theme_mode'), 'dark');
  expect(p.getBool('dg_onboarding_seen'), isTrue);
  expect(await s.readReference(_prodPurchase), '{"pago":9}');
}

void main() {
  late SecureStorageService secure;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    secure = SecureStorageService();
  });

  group('Aislamiento de datos locales por ambiente', () {
    test('Production → Demo elimina sesión y datos comerciales', () async {
      final prefs = await _prefs(_commercialPrefs);
      await _seedSession(secure, marker: _prod);
      expect(await _guard(secure, prefs, 'demo').ensure(), isTrue);
      await _expectCleared(secure, prefs);
      expect(
        await secure.readReference(EnvironmentOriginGuard.markerKey),
        _demo,
      );
    });

    test('Demo → Production elimina sesión y datos comerciales', () async {
      final prefs = await _prefs(_commercialPrefs);
      await _seedSession(secure, marker: _demo);
      expect(await _guard(secure, prefs, 'production').ensure(), isTrue);
      await _expectCleared(secure, prefs);
      expect(
        await secure.readReference(EnvironmentOriginGuard.markerKey),
        _prod,
      );
    });

    test('App normal sin marcador (versión anterior) se trata como transición',
        () async {
      final prefs = await _prefs(_commercialPrefs);
      await _seedSession(secure);
      expect(await _guard(secure, prefs, 'demo').ensure(), isTrue);
      await _expectCleared(secure, prefs);
    });

    test('Reinicio en el mismo ambiente conserva la sesión', () async {
      final prefs = await _prefs(_commercialPrefs);
      await _seedSession(secure, marker: _demo);
      expect(await _guard(secure, prefs, 'demo').ensure(), isFalse);
      expect(await _guard(secure, prefs, 'demo').ensure(), isFalse);
      expect(await secure.readAccessToken(), 'access');
      expect(await secure.readPendingPaymentJson(), '{"op":2}');
      expect(prefs.getString('dg_u_7_cart'), '[{"producto":1}]');
      expect(prefs.getInt('dg_selected_branch_id'), 3);
    });

    test('QA sin marcador se adopta sin cerrar sesión', () async {
      final prefs = await _prefs(_commercialPrefs);
      await _seedSession(secure);
      expect(await _guard(secure, prefs, 'staging').ensure(), isFalse);
      expect(await secure.readAccessToken(), 'access');
      expect(await secure.readPendingPaymentJson(), '{"op":2}');
      expect(prefs.getString('dg_u_7_cart'), '[{"producto":1}]');
      expect(await secure.readReference(EnvironmentOriginGuard.markerKey), _qa);
      expect(await _guard(secure, prefs, 'staging').ensure(), isFalse);
    });

    test('Ambiente no autorizado bloquea sin tocar datos', () async {
      final prefs = await _prefs(_commercialPrefs);
      await _seedSession(secure, marker: _prod);
      final guard = EnvironmentOriginGuard(
        secure: secure,
        prefs: prefs,
        env: 'demo',
        apiBaseUrl: AppConfig.productionApiUrl,
      );
      await expectLater(
        guard.ensure(),
        throwsA(isA<EnvironmentOriginException>()),
      );
      expect(await secure.readAccessToken(), 'access');
      expect(
        await secure.readReference(EnvironmentOriginGuard.markerKey),
        _prod,
      );
    });

    test('Almacenamiento ilegible bloquea el arranque', () async {
      final prefs = await _prefs(_commercialPrefs);
      await expectLater(
        _guard(_FailingStorage(), prefs, 'demo').ensure(),
        throwsA(isA<EnvironmentOriginException>()),
      );
    });

    test('Limpieza no verificada bloquea y no guarda el marcador', () async {
      final prefs = await _prefs(_commercialPrefs);
      final sticky = _StickyStorage();
      await sticky.writeReference(EnvironmentOriginGuard.markerKey, _prod);
      await expectLater(
        _guard(sticky, prefs, 'demo').ensure(),
        throwsA(isA<EnvironmentOriginException>()),
      );
      expect(
        await sticky.readReference(EnvironmentOriginGuard.markerKey),
        isNull,
      );
    });
  });
}
