import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/features/auth/domain/services/external_auth_contract.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Contratos de autenticación externa y refresh V3.5.0', () {
    test(
        'AppConfig bloquea Google sin ambiente válido y refresh tokens para FastAPI V3.5.0',
        () {
      expect(
        AppConfig.supportsGoogleSignIn,
        AppConfig.isProduction || AppConfig.isDemo,
      );
      expect(
        AppConfig.validateEnvironment(envOverride: '', urlOverride: '').isValid,
        isFalse,
      );
      expect(AppConfig.supportsRefreshTokens, isTrue);
      expect(AppConfig.supportsSessionManagement, isTrue);
    });

    test('UnsupportedGoogleSignInAdapter nunca simula login exitoso', () async {
      const adapter = UnsupportedGoogleSignInAdapter();
      expect(adapter.isSupported, isFalse);
      await expectLater(
        adapter.authenticate(nonce: 'nonce-prueba'),
        throwsA(isA<AppException>()),
      );
    });

    test(
        'AndroidGoogleSignInAdapter rechaza ejecución sin GOOGLE_WEB_CLIENT_ID',
        () async {
      const adapter = AndroidGoogleSignInAdapter(serverClientId: '');
      await expectLater(
        adapter.authenticate(nonce: 'nonce-valido'),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'google_client_id_missing',
          ),
        ),
      );
    });

    test('UnsupportedTokenRefreshAdapter devuelve null sin simular renovación',
        () async {
      const adapter = UnsupportedTokenRefreshAdapter();
      expect(adapter.isSupported, isFalse);
      expect(await adapter.refreshSession(), isNull);
    });
  });
}
