import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/core/config/app_config.dart';
import 'package:dulcegestion_mobile/core/network/auth_interceptor.dart';
import 'package:dulcegestion_mobile/core/storage/secure_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Storage extends Mock implements SecureStorageService {}

class _UnauthorizedAdapter implements HttpClientAdapter {
  _UnauthorizedAdapter(this.onFetch);

  final void Function(RequestOptions) onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    onFetch(options);
    return ResponseBody.fromString('', 401);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('Un 401 tardío de otra sesión conserva la sesión actual', () async {
    final storage = _Storage();
    when(() => storage.generation).thenReturn(0);
    var token = 'sesion-anterior';
    when(storage.readAccessToken).thenAnswer((_) async => token);
    var expirations = 0;
    final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
    addTearDown(dio.close);
    dio.interceptors.add(
      AuthInterceptor(
        secureStorage: storage,
        onSessionExpired: () => expirations++,
      ),
    );
    dio.httpClientAdapter = _UnauthorizedAdapter((options) {
      expect(options.headers['Authorization'], 'Bearer sesion-anterior');
      token = 'sesion-actual';
    });
    await expectLater(dio.get<void>('/auth/me'), throwsA(isA<DioException>()));
    expect(expirations, 0);

    dio.httpClientAdapter = _UnauthorizedAdapter((options) {
      expect(options.headers['Authorization'], 'Bearer sesion-actual');
    });
    await expectLater(dio.get<void>('/auth/me'), throwsA(isA<DioException>()));
    expect(expirations, 1);
  });
}
