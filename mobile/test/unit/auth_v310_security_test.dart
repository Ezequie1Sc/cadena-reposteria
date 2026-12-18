import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dulcegestion_mobile/shared/providers/core_providers.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/errors/app_exception.dart';
import 'package:dulcegestion_mobile/core/network/api_endpoints.dart';
import 'package:dulcegestion_mobile/core/network/auth_interceptor.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:dulcegestion_mobile/features/auth/data/repositories/auth_repository.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:dulcegestion_mobile/features/auth/domain/services/external_auth_contract.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemorySecureStorage extends SecureStorageService {
  final Map<String, String> _map = {};

  @override
  Future<void> clearPendingCheckout() async {}
  @override
  Future<void> clearPendingPayment() async {}
  @override
  Future<void> saveAccessToken(String token) async => _map['access'] = token;

  @override
  Future<String?> readAccessToken() async => _map['access'];

  @override
  Future<void> deleteAccessToken() async => _map.remove('access');

  @override
  Future<void> saveRefreshToken(String token) async => _map['refresh'] = token;

  @override
  Future<String?> readRefreshToken() async => _map['refresh'];

  @override
  Future<void> deleteRefreshToken() async => _map.remove('refresh');

  @override
  Future<void> saveSessionId(String sessionId) async =>
      _map['session'] = sessionId;

  @override
  Future<String?> readSessionId() async => _map['session'];

  @override
  Future<void> deleteSessionId() async => _map.remove('session');
}

class _FunctionAdapter implements HttpClientAdapter {
  _FunctionAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      _handler(options);

  @override
  void close({bool force = false}) {}
}

class _Selector implements GoogleSignInAdapter {
  _Selector(this.scenario);
  final String scenario;
  final nonces = <String>[];
  @override
  bool get isSupported => true;
  @override
  Future<void> signOut() async {}
  @override
  Future<GoogleIdentityPayload> authenticate({required String nonce}) async {
    nonces.add(nonce);
    final second = nonces.length == 2;
    if (second && scenario == 'cancelación') {
      throw const AppException(
        type: AppErrorType.unknown,
        code: 'google_cancelled',
        message: 'Cancelado',
      );
    }
    final claims = {
      'nonce': second && scenario == 'token repetido' ? nonces.first : nonce,
      'sub': second && scenario == 'otra identidad' ? 'otra' : 'cliente',
    };
    final payload = base64Url.encode(utf8.encode(jsonEncode(claims)));
    return GoogleIdentityPayload(
      idToken: 'a.$payload.b',
      email: 'cliente@example.test',
    );
  }
}

void main() {
  for (final scenario in [
    'acceso directo',
    'vinculación',
    'nonce vacío',
    'nonce repetido',
    'token repetido',
    'otra identidad',
    'contraseña',
    'inactivo',
    'administrador',
    'cancelación',
    'fallo de vinculación',
    'otro conflicto',
  ]) {
    test('Proveedor Google: $scenario', () async {
      final selector = _Selector(scenario);
      final storage = _InMemorySecureStorage();
      final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
      addTearDown(dio.close);
      final calls = <String>[];
      final tokens = <String>[];
      var challenges = 0;
      final session = {
        'access_token': 'temporary',
        'refresh_token': 'rotating',
        'session_id': 'created',
        'perfil': {
          'id': 1,
          'rol_id': scenario == 'administrador' ? 1 : 3,
          'activo': scenario != 'inactivo',
          'email': 'cliente@example.test',
          'cliente_id': 8,
        },
      };
      late ProviderContainer container;
      dio.httpClientAdapter = _FunctionAdapter((request) async {
        calls.add(request.path);
        Object data = {};
        var status = 200;
        if (request.path == ApiEndpoints.googleChallenge) {
          challenges++;
          data = {
            'nonce': scenario == 'nonce vacío'
                ? ' '
                : scenario == 'nonce repetido'
                    ? '1'
                    : challenges.toString(),
          };
        } else if (request.path == ApiEndpoints.googleAuth) {
          tokens.add(
            (request.data as Map<String, dynamic>)['id_token'] as String,
          );
          status = scenario == 'acceso directo' ? 200 : 409;
          data = status == 200
              ? session
              : {
                  'detail': scenario == 'otro conflicto'
                      ? 'Conflicto de identidad'
                      : 'Ya existe un usuario con este correo electrónico',
                };
        } else if (request.path == ApiEndpoints.login) {
          status = scenario == 'contraseña' ? 401 : 200;
          data = session;
        } else if (request.path == ApiEndpoints.googleLink ||
            request.path == ApiEndpoints.sessionById('created')) {
          expect(request.headers['Authorization'], 'Bearer temporary');
          expect(container.read(authProvider).isAuthenticated, isFalse);
          expect(await storage.readAccessToken(), isNull);
          if (request.path == ApiEndpoints.googleLink) {
            tokens.add(
              (request.data as Map<String, dynamic>)['id_token'] as String,
            );
            expect(
              (request.data as Map<String, dynamic>)['password'],
              'fixture',
            );
            status = scenario == 'fallo de vinculación' ? 503 : 204;
          }
        } else {
          fail('Ruta inesperada');
        }
        return ResponseBody.fromString(
          jsonEncode(data),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      container = ProviderContainer(
        overrides: [
          secureStorageServiceProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(AuthRepository(dio)),
          googleSignInAdapterProvider.overrideWithValue(selector),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(authProvider.notifier);
      await notifier.restoreSession();
      notifier.setPendingRedirect('/pedidos');
      if (scenario == 'acceso directo') {
        await notifier.loginWithGoogle();
        expect(selector.nonces, ['1']);
      } else if (scenario == 'nonce vacío' || scenario == 'otro conflicto') {
        await expectLater(
          notifier.loginWithGoogle(),
          throwsA(isA<AppException>()),
        );
        expect(calls, isNot(contains(ApiEndpoints.login)));
      } else {
        late GoogleAccountLinkRequired request;
        try {
          await notifier.loginWithGoogle();
          fail('Falta confirmación');
        } on GoogleAccountLinkRequired catch (e) {
          request = e;
        }
        final link = notifier.linkGoogleWithCredentials(
          email: 'cliente@example.test',
          password: 'fixture',
          request: request,
        );
        if (scenario == 'vinculación') {
          await link;
          expect(selector.nonces, ['1', '2']);
          expect(tokens.toSet(), hasLength(2));
        } else {
          await expectLater(link, throwsA(isA<AppException>()));
          expect(
            calls.where((p) => p == ApiEndpoints.sessionById('created')),
            hasLength(scenario == 'contraseña' ? 0 : 1),
          );
          expect(
            calls.contains(ApiEndpoints.googleLink),
            scenario == 'fallo de vinculación',
          );
        }
      }
      final success = scenario == 'acceso directo' || scenario == 'vinculación';
      expect(container.read(authProvider).isAuthenticated, success);
      expect(await storage.readAccessToken(), success ? 'temporary' : null);
      if (!success) {
        expect(
          container.read(authProvider).pendingRedirectLocation,
          '/pedidos',
        );
      }
      expect(calls, isNot(contains(ApiEndpoints.logout)));
    });
  }
  for (final scenario in [
    'resultado incierto',
    'respuesta incompleta',
    'logout durante refresh',
  ]) {
    test(scenario, () async {
      final storage = _InMemorySecureStorage();
      await storage.saveSessionTokens(
        accessToken: 'old',
        refreshToken: 'once',
        sessionId: 'created',
      );
      final started = Completer<void>();
      final released = Completer<void>();
      final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
      addTearDown(dio.close);
      var calls = 0;
      dio.httpClientAdapter = _FunctionAdapter((request) async {
        calls++;
        started.complete();
        await released.future;
        if (scenario == 'resultado incierto') {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.sendTimeout,
          );
        }
        final body = {
          'access_token': 'fresh',
          if (scenario != 'respuesta incompleta') 'refresh_token': 'next',
        };
        return ResponseBody.fromString(
          jsonEncode(body),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final adapter =
          ApiTokenRefreshAdapter(secureStorage: storage, refreshDio: dio);
      final pending = adapter.refreshSession();
      await started.future;
      if (scenario == 'logout durante refresh') {
        final logoutDio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
        addTearDown(logoutDio.close);
        logoutDio.httpClientAdapter = _FunctionAdapter((options) async {
          expect(options.path, ApiEndpoints.logout);
          return ResponseBody.fromString('', 204);
        });
        final container = ProviderContainer(
          overrides: [
            secureStorageServiceProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(AuthRepository(logoutDio)),
            googleSignInAdapterProvider.overrideWithValue(_Selector('logout')),
          ],
        );
        addTearDown(container.dispose);
        await container.read(authProvider.notifier).logout();
        expect(container.read(authProvider).isAuthenticated, isFalse);
      }
      released.complete();
      expect(await pending, isNull);
      expect(await adapter.refreshSession(), isNull);
      expect(calls, 1);
      if (scenario == 'logout durante refresh') {
        expect(await storage.readAccessToken(), isNull);
      }
    });
  }
  group('Seguridad de autenticación y sesiones V3.5.0', () {
    test(
        'Login envía persistent_session=true y procesa refresh_token y session_id',
        () async {
      Map<String, dynamic>? capturedBody;
      final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              capturedBody = options.data as Map<String, dynamic>?;
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'access_token': 'jwt-access-1',
                    'refresh_token': 'refresh-opaque-64-chars',
                    'session_id': 'sess-abc-123',
                    'token_type': 'bearer',
                  },
                ),
              );
            },
          ),
        );
      addTearDown(dio.close);

      final result = await AuthRepository(dio).login(
        identifier: 'cliente@dulcegestion.mx',
        password: 'PasswordSegura12345!',
      );
      expect(capturedBody?['persistent_session'], isTrue);
      expect(result.accessToken, 'jwt-access-1');
      expect(result.refreshToken, 'refresh-opaque-64-chars');
      expect(result.sessionId, 'sess-abc-123');
    });

    test('Google Sign-In solicita challenge nonce y maneja 409 de vinculación',
        () async {
      final visited = <String>[];
      final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              visited.add('${options.method} ${options.path}');
              if (options.path == ApiEndpoints.googleChallenge) {
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: {'nonce': 'nonce-unico-5min'},
                  ),
                );
                return;
              }
              if (options.path == ApiEndpoints.googleAuth) {
                handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response(
                      requestOptions: options,
                      statusCode: 409,
                      data: {
                        'detail':
                            'Esta cuenta ya existe con contraseña. Inicia sesión para vincular Google.',
                      },
                    ),
                  ),
                );
                return;
              }
              if (options.path == ApiEndpoints.googleLink) {
                handler.resolve(
                  Response(requestOptions: options, statusCode: 204),
                );
                return;
              }
              handler.next(options);
            },
          ),
        );
      addTearDown(dio.close);

      final repo = AuthRepository(dio);
      final nonce = await repo.requestGoogleChallenge();
      expect(nonce, 'nonce-unico-5min');

      await expectLater(
        repo.authenticateWithGoogle(idToken: 'google-id-token'),
        throwsA(isA<AppException>().having((e) => e.statusCode, 'status', 409)),
      );

      await repo.linkGoogleAccount(
        idToken: 'otra-credencial',
        password: 'PasswordSegura12345!',
      );
      expect(visited, [
        'POST /auth/google/challenge',
        'POST /auth/google',
        'POST /auth/google/link',
      ]);
    });

    test(
        'ApiTokenRefreshAdapter coordina single-flight ante llamadas concurrentes',
        () async {
      final storage = _InMemorySecureStorage();
      await storage.saveRefreshToken('refresh-inicial');

      var refreshCalls = 0;
      final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              refreshCalls++;
              await Future<void>.delayed(const Duration(milliseconds: 25));
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'access_token': 'nuevo-access',
                    'refresh_token': 'nuevo-refresh-rotado',
                    'session_id': 'sess-rotada',
                  },
                ),
              );
            },
          ),
        );
      addTearDown(dio.close);

      final adapter = ApiTokenRefreshAdapter(
        secureStorage: storage,
        refreshDio: dio,
      );

      final results = await Future.wait([
        adapter.refreshSession(),
        adapter.refreshSession(),
        adapter.refreshSession(),
      ]);

      expect(refreshCalls, 1);
      expect(results.every((r) => r?.accessToken == 'nuevo-access'), isTrue);
      expect(await storage.readAccessToken(), 'nuevo-access');
      expect(await storage.readRefreshToken(), 'nuevo-refresh-rotado');
      expect(await storage.readSessionId(), 'sess-rotada');
    });

    test('Refresh rechazado con 401 elimina el refresh token para no reusarlo',
        () async {
      final storage = _InMemorySecureStorage();
      await storage.saveRefreshToken('refresh-revocado');

      final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response(requestOptions: options, statusCode: 401),
                ),
              );
            },
          ),
        );
      addTearDown(dio.close);

      final adapter = ApiTokenRefreshAdapter(
        secureStorage: storage,
        refreshDio: dio,
      );
      final refreshed = await adapter.refreshSession();
      expect(refreshed, isNull);
      expect(await storage.readRefreshToken(), isNull);
    });

    test(
        'AuthInterceptor nunca reintenta automáticamente POST comerciales mutables',
        () {
      expect(
        AuthInterceptor.isSafeToAutoRetry(
          RequestOptions(path: ApiEndpoints.me, method: 'GET'),
        ),
        isTrue,
      );
      expect(
        AuthInterceptor.isSafeToAutoRetry(
          RequestOptions(path: ApiEndpoints.mobileQuotes, method: 'POST'),
        ),
        isTrue,
      );
      expect(
        AuthInterceptor.isSafeToAutoRetry(
          RequestOptions(path: ApiEndpoints.mobileCheckout, method: 'POST'),
        ),
        isFalse,
      );
      expect(
        AuthInterceptor.isSafeToAutoRetry(
          RequestOptions(
            path: ApiEndpoints.mobileCheckoutPro(12),
            method: 'POST',
          ),
        ),
        isFalse,
      );
      expect(
        AuthInterceptor.isSafeToAutoRetry(
          RequestOptions(path: ApiEndpoints.payments, method: 'POST'),
        ),
        isFalse,
      );
    });

    test(
        'AuthInterceptor renueva y reintenta GET protegido tras 401 sin cerrar sesión',
        () async {
      final storage = _InMemorySecureStorage();
      await storage.saveAccessToken('expired-jwt');
      await storage.saveRefreshToken('valid-refresh');

      final refreshDio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'access_token': 'fresh-jwt',
                    'refresh_token': 'fresh-refresh',
                  },
                ),
              );
            },
          ),
        );
      addTearDown(refreshDio.close);

      var expirations = 0;
      final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
      addTearDown(dio.close);
      dio.interceptors.add(
        AuthInterceptor(
          secureStorage: storage,
          onSessionExpired: () => expirations++,
          tokenRefreshAdapter: ApiTokenRefreshAdapter(
            secureStorage: storage,
            refreshDio: refreshDio,
          ),
          retryDio: dio,
        ),
      );
      dio.httpClientAdapter = _FunctionAdapter((options) async {
        if (options.headers['Authorization'] == 'Bearer expired-jwt') {
          return ResponseBody.fromString('', 401);
        }
        return ResponseBody.fromString(
          '{"ok":true}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final response = await dio.get<Map<String, dynamic>>(ApiEndpoints.me);
      expect(response.statusCode, 200);
      expect(expirations, 0);
      expect(await storage.readAccessToken(), 'fresh-jwt');
    });

    test(
        'AuthSessionInfo serializa únicamente campos reales de GET /auth/sessions',
        () {
      final session = AuthSessionInfo.fromJson({
        'id': 'f47ac10b-58cc-4372-a567-0e02b2c3d479',
        'creada': '2026-12-08T10:00:00Z',
        'ultima_actividad': '2026-12-08T18:30:00Z',
        'vence': '2027-01-07T10:00:00Z',
      });
      expect(session.id, 'f47ac10b-58cc-4372-a567-0e02b2c3d479');
      expect(session.shortReference, 'F47AC10B…');
    });
  });
}
