import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/network/origin_guard.dart';
import 'package:flutter_test/flutter_test.dart';

const _normal = 'com.dulcegestion.mobile';
const _qa = 'com.dulcegestion.mobile.staging';

Map<String, dynamic> _info(String flavor, String appId, String url) => {
      'flavor': flavor,
      'flavorEnv': flavor,
      'packageName': appId,
      'applicationId': appId,
      'authorizedApiUrl': url,
    };

Future<bool> _allowed(OriginGuard guard, String url) async {
  final dio = Dio()
    ..interceptors.add(guard)
    ..httpClientAdapter = _OkAdapter();
  try {
    await dio.get<dynamic>(url);
    return true;
  } on DioException catch (e) {
    return e.type == DioExceptionType.badResponse;
  }
}

class _OkAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<List<int>>? s,
    Future<void>? c,
  ) async =>
      ResponseBody.fromString('{}', 200);
}

void main() {
  group('App normal de demostración contra Staging Sandbox', () {
    test('demo exige package normal y backend Staging', () {
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'demo',
          urlOverride: AppConfig.stagingApiUrl,
          nativeFlavor: 'demo',
          nativeAppId: _normal,
        ).isValid,
        isTrue,
      );
      expect(AppConfig.parseEnvironment('demo'), AppEnvironment.demo);
    });

    test('demo nunca acepta el backend Production ni el package QA', () {
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'demo',
          urlOverride: AppConfig.productionApiUrl,
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'demo',
          urlOverride: AppConfig.stagingApiUrl,
          nativeAppId: _qa,
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'demo',
          urlOverride: AppConfig.stagingApiUrl,
          nativeFlavor: 'production',
        ).isValid,
        isFalse,
      );
    });

    test('Production y QA conservan sus combinaciones exactas', () {
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'production',
          urlOverride: AppConfig.stagingApiUrl,
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'staging',
          urlOverride: AppConfig.stagingApiUrl,
          nativeAppId: _normal,
        ).isValid,
        isFalse,
      );
      expect(
        AppConfig.validateEnvironment(
          envOverride: 'production',
          urlOverride: AppConfig.productionApiUrl,
          nativeFlavor: 'production',
          nativeAppId: _normal,
        ).isValid,
        isTrue,
      );
    });

    test('matchesAndroid valida el flavor nativo demo', () {
      expect(
        AppConfig.matchesAndroid(
          _info('demo', _normal, AppConfig.stagingApiUrl),
          env: 'demo',
          url: AppConfig.stagingApiUrl,
        ),
        isTrue,
      );
      expect(
        AppConfig.matchesAndroid(
          _info('production', _normal, AppConfig.productionApiUrl),
          env: 'demo',
          url: AppConfig.stagingApiUrl,
        ),
        isFalse,
      );
    });

    test('OriginGuard: Google permitido en demo y bloqueado en QA', () async {
      const s = AppConfig.stagingApiUrl;
      expect(
        await _allowed(
          const OriginGuard(base: s, env: 'demo'),
          '$s/auth/google/challenge',
        ),
        isTrue,
      );
      expect(
        await _allowed(
          const OriginGuard(base: s, env: 'staging'),
          '$s/auth/google/challenge',
        ),
        isFalse,
      );
      expect(
        await _allowed(const OriginGuard(base: s, env: 'staging'), '$s/movil'),
        isTrue,
      );
    });

    test('OriginGuard rechaza combinaciones no autorizadas', () async {
      const p = AppConfig.productionApiUrl;
      const s = AppConfig.stagingApiUrl;
      expect(
        await _allowed(const OriginGuard(base: p, env: 'demo'), '$p/movil'),
        isFalse,
      );
      expect(
        await _allowed(
          const OriginGuard(base: s, env: 'production'),
          '$s/movil',
        ),
        isFalse,
      );
      expect(
        await _allowed(const OriginGuard(base: s, env: 'demo'), '$p/movil'),
        isFalse,
      );
    });
  });
}
