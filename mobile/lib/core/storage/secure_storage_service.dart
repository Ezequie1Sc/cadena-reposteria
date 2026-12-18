import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Almacenamiento cifrado respaldado por Android Keystore / iOS Keychain para
/// tokens JWT, refresh token rotatorio, session_id y llaves de idempotencia.
class SecureStorageService {
  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                resetOnError: false,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  Future<String?> readReference(String key) => _storage.read(key: key);
  Future<void> writeReference(String key, String? value) => value == null
      ? _storage.delete(key: key)
      : _storage.write(key: key, value: value);

  static const _keyAccessToken = 'dg_access_token';
  static const _keyRefreshToken = 'dg_refresh_token';
  static const _keySessionId = 'dg_session_id';
  static const _keyPendingCheckout = 'dg_pending_checkout_op';
  static const _keyPendingPayment = 'dg_pending_payment_op';

  Future<void> saveAccessToken(String token) =>
      _storage.write(key: _keyAccessToken, value: token);

  Future<String?> readAccessToken() => _storage.read(key: _keyAccessToken);

  Future<void> deleteAccessToken() => _storage.delete(key: _keyAccessToken);

  Future<void> saveRefreshToken(String token) =>
      _storage.write(key: _keyRefreshToken, value: token);

  Future<String?> readRefreshToken() => _storage.read(key: _keyRefreshToken);

  Future<void> deleteRefreshToken() => _storage.delete(key: _keyRefreshToken);

  Future<void> saveSessionId(String sessionId) =>
      _storage.write(key: _keySessionId, value: sessionId);

  Future<String?> readSessionId() => _storage.read(key: _keySessionId);

  Future<void> deleteSessionId() => _storage.delete(key: _keySessionId);

  Future<void> _queue = Future.value();
  int _generation = 0;
  int get generation => _generation;

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<String?> consumeRefresh(int generation) => _serialized(() async {
        if (generation != _generation) return null;
        final token = await readRefreshToken();
        if (token != null) await deleteRefreshToken();
        return token;
      });

  Future<bool> commitRotation(
    int generation,
    String access,
    String refresh,
    String? session,
  ) =>
      _serialized(() async {
        if (generation != _generation) return false;
        await _writeTokens(access, refresh, session ?? await readSessionId());
        return generation == _generation;
      });

  Future<void> saveSessionTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
  }) {
    _generation++;
    return _serialized(
      () => _writeTokens(accessToken, refreshToken, sessionId),
    );
  }

  Future<void> _writeTokens(
    String access,
    String? refresh,
    String? session,
  ) async {
    try {
      await deleteAccessToken();
      if (session == null || session.isEmpty) {
        await deleteSessionId();
      } else {
        await saveSessionId(session);
      }
      if (refresh == null || refresh.isEmpty) {
        await deleteRefreshToken();
      } else {
        await saveRefreshToken(refresh);
      }
      await saveAccessToken(access);
    } catch (_) {
      await _erase();
      rethrow;
    }
  }

  Future<void> _erase() => Future.wait(
        [deleteAccessToken(), deleteRefreshToken(), deleteSessionId()],
      );
  Future<void> clearSessionTokens() {
    _generation++;
    return _serialized(_erase);
  }

  Future<void> savePendingCheckoutJson(String json) =>
      _storage.write(key: _keyPendingCheckout, value: json);

  Future<String?> readPendingCheckoutJson() =>
      _storage.read(key: _keyPendingCheckout);

  Future<void> clearPendingCheckout() =>
      _storage.delete(key: _keyPendingCheckout);

  Future<void> savePendingPaymentJson(String json) =>
      _storage.write(key: _keyPendingPayment, value: json);

  Future<String?> readPendingPaymentJson() =>
      _storage.read(key: _keyPendingPayment);

  Future<void> clearPendingPayment() =>
      _storage.delete(key: _keyPendingPayment);

  Future<void> clearAllPrivateData() async {
    await clearSessionTokens();
    await clearPendingCheckout();
    await clearPendingPayment();
  }
}
