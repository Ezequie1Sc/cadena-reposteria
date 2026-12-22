import 'dart:convert';
import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../data/repositories/auth_repository.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/session_profile.dart';
import '../../domain/services/external_auth_contract.dart';

enum AuthStatus { initializing, unauthenticated, authenticated, sessionExpired }

class AuthState extends Equatable {
  const AuthState({
    required this.status,
    this.profile,
    this.pendingRedirectLocation,
    this.sessionId,
  });

  const AuthState.initializing() : this(status: AuthStatus.initializing);
  const AuthState.unauthenticated({String? pendingRedirectLocation})
      : this(
          status: AuthStatus.unauthenticated,
          pendingRedirectLocation: pendingRedirectLocation,
        );
  const AuthState.authenticated(SessionProfile profile, {String? sessionId})
      : this(
          status: AuthStatus.authenticated,
          profile: profile,
          sessionId: sessionId,
        );
  const AuthState.sessionExpired({String? pendingRedirectLocation})
      : this(
          status: AuthStatus.sessionExpired,
          pendingRedirectLocation: pendingRedirectLocation,
        );

  final AuthStatus status;
  final SessionProfile? profile;
  final String? pendingRedirectLocation;
  final String? sessionId;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && profile != null;

  @override
  List<Object?> get props => [
        status,
        profile,
        pendingRedirectLocation,
        sessionId,
      ];
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(dioClientProvider).instance);
});

final authSessionsProvider =
    FutureProvider.autoDispose<List<AuthSessionInfo>>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated) return const [];
  return ref.watch(authRepositoryProvider).listSessions();
});

final authProvider =
    NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

class AuthNotifier extends Notifier<AuthState> {
  StreamSubscription<void>? _expiredSub;

  @override
  AuthState build() {
    _expiredSub?.cancel();
    _expiredSub = ref
        .watch(sessionExpiredEventsProvider)
        .stream
        .listen((_) => _handleExpiredSession());
    ref.onDispose(() => _expiredSub?.cancel());
    return const AuthState.initializing();
  }

  Future<void> restoreSession() async {
    if (_busy || state.status != AuthStatus.initializing) return;
    _busy = true;
    final epoch = _epoch;
    final storage = ref.read(secureStorageServiceProvider);

    try {
      var token = await storage.readAccessToken().timeout(
            const Duration(seconds: 10),
          );
      var sessionId = await storage.readSessionId().timeout(
            const Duration(seconds: 5),
          );

      if (token == null || token.isEmpty) {
        final refreshToken = await storage.readRefreshToken().timeout(
              const Duration(seconds: 5),
            );
        if (refreshToken == null || refreshToken.isEmpty) {
          state = const AuthState.unauthenticated();
          return;
        }
        final refreshed =
            await ref.read(tokenRefreshAdapterProvider).refreshSession();
        if (refreshed == null || refreshed.accessToken.isEmpty) {
          await storage.clearSessionTokens();
          state = const AuthState.sessionExpired();
          return;
        }
        token = refreshed.accessToken;
        sessionId = refreshed.sessionId ?? sessionId;
      }

      final repo = ref.read(authRepositoryProvider);
      var profile = await repo.fetchProfile();

      if (!profile.isClient || !profile.active) {
        await storage.clearAllPrivateData();
        state = const AuthState.unauthenticated();
        return;
      }

      if (profile.customerId == null) {
        final cid = await repo.ensureCustomerProfile();
        profile = profile.copyWith(customerId: cid);
      }

      final latestSessionId = await storage.readSessionId() ?? sessionId;
      if (epoch == _epoch) {
        state = AuthState.authenticated(profile, sessionId: latestSessionId);
      }
    } on AppException catch (e) {
      if (epoch != _epoch) return;
      if (e.type == AppErrorType.unauthorized ||
          e.type == AppErrorType.forbidden) {
        state = const AuthState.sessionExpired();
        try {
          await storage.clearAllPrivateData().timeout(
                const Duration(seconds: 5),
              );
        } catch (_) {}
      } else {
        state = const AuthState.unauthenticated();
      }
    } catch (_) {
      if (epoch != _epoch) return;
      state = const AuthState.unauthenticated();
    } finally {
      _busy = false;
    }
  }

  bool _busy = false;
  bool _loggingOut = false;
  int _epoch = 0;
  GoogleAccountLinkRequired? _pending;
  static const _invalid = AppException(
    type: AppErrorType.forbidden,
    message: 'No se pudo verificar la cuenta seleccionada.',
  );

  Future<void> _run(Future<void> Function(int) action) async {
    if (_busy || _loggingOut || state.isAuthenticated) throw _invalid;
    _busy = true;
    try {
      await action(_epoch);
    } finally {
      _busy = false;
    }
  }

  void _check(int epoch) {
    if (epoch != _epoch) throw _invalid;
  }

  Future<void> _finish(
    LoginResult result,
    int epoch, {
    Future<void> Function(SessionProfile)? link,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final storage = ref.read(secureStorageServiceProvider);
    final bearer = result.accessToken;
    try {
      _check(epoch);
      if (bearer.isEmpty) throw _invalid;
      var profile = result.profile ?? await repo.fetchProfile(bearer: bearer);
      if (!profile.isClient || !profile.active) throw _invalid;
      _check(epoch);
      if (link != null) await link(profile);
      _check(epoch);
      if (profile.customerId == null) {
        profile = profile.copyWith(
          customerId: await repo.ensureCustomerProfile(bearer: bearer),
        );
      }
      _check(epoch);
      await storage.saveSessionTokens(
        accessToken: bearer,
        refreshToken: result.refreshToken,
        sessionId: result.sessionId,
      );
      _check(epoch);
      state = AuthState.authenticated(profile, sessionId: result.sessionId);
    } catch (_) {
      final id = result.sessionId;
      if (id != null && id.isNotEmpty && bearer.isNotEmpty) {
        try {
          await repo.revokeSession(id, bearer: bearer);
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> login({required String email, required String password}) =>
      _run((epoch) async {
        _pending = null;
        await _finish(
          await ref
              .read(authRepositoryProvider)
              .login(identifier: email, password: password),
          epoch,
        );
      });

  // Comprobación local de coherencia. FastAPI verifica firma, audiencia y nonce.
  String _subject(GoogleIdentityPayload identity, String nonce) {
    try {
      final parts = identity.idToken.split('.');
      if (parts.length == 3) {
        final claims = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        );
        if (claims is Map &&
            claims['nonce'] == nonce &&
            claims['sub'] is String &&
            (claims['sub'] as String).isNotEmpty) {
          return claims['sub'] as String;
        }
      }
    } on FormatException {
      throw _invalid;
    }
    throw _invalid;
  }

  GoogleSignInAdapter _google(AuthRepository repo) {
    final adapter = ref.read(googleSignInAdapterProvider);
    if (adapter is AndroidGoogleSignInAdapter &&
        AppConfig.isDemo &&
        !AppConfig.hasGoogleClientId &&
        repo.challengeAudience != null) {
      return AndroidGoogleSignInAdapter(serverClientId: repo.challengeAudience);
    }
    return adapter;
  }

  Future<void> loginWithGoogle() => _run((epoch) async {
        _pending = null;
        final repo = ref.read(authRepositoryProvider);
        final nonce = await repo.requestGoogleChallenge();
        if (nonce.trim().isEmpty) throw _invalid;
        final identity = await _google(repo).authenticate(nonce: nonce);
        final subject = _subject(identity, nonce);
        _check(epoch);
        late LoginResult result;
        try {
          result = await repo.authenticateWithGoogle(idToken: identity.idToken);
        } on AppException catch (e) {
          _check(epoch);
          if (e.statusCode == 409 &&
              e.message == 'Ya existe un usuario con este correo electrónico') {
            final request = GoogleAccountLinkRequired(
              subject: subject,
              nonce: nonce,
              email: identity.email,
              message:
                  'Ya existe una cuenta con contraseña. Confirma si deseas vincularla.',
            );
            _pending = request;
            throw request;
          }
          rethrow;
        }
        await _finish(result, epoch);
      });

  void cancelGoogleLink(GoogleAccountLinkRequired request) {
    if (identical(_pending, request)) _pending = null;
  }

  Future<void> linkGoogleWithCredentials({
    required String email,
    required String password,
    required GoogleAccountLinkRequired request,
  }) =>
      _run((epoch) async {
        if (!identical(request, _pending)) throw _invalid;
        _pending = null;
        final repo = ref.read(authRepositoryProvider);
        final result = await repo.login(identifier: email, password: password);
        await _finish(
          result,
          epoch,
          link: (profile) async {
            final expected = request.email?.trim().toLowerCase();
            if (expected == null ||
                expected.isEmpty ||
                profile.email?.trim().toLowerCase() != expected ||
                email.trim().toLowerCase() != expected) {
              throw _invalid;
            }
            final nonce = await repo.requestGoogleChallenge();
            if (nonce.isEmpty || nonce == request.nonce) throw _invalid;
            final identity = await _google(repo).authenticate(nonce: nonce);
            if (_subject(identity, nonce) != request.subject ||
                identity.email?.trim().toLowerCase() != expected) {
              throw _invalid;
            }
            _check(epoch);
            await repo.linkGoogleAccount(
              idToken: identity.idToken,
              password: password,
              bearer: result.accessToken,
            );
          },
        );
      });

  Future<void> registerAndLogin({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
    String? phone,
    String? verification,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    await _run((epoch) async {
      _pending = null;
      await repo.register(
        firstName: firstName,
        lastName: lastName,
        email: email,
        password: password,
        phone: phone,
        verification: verification,
      );
      _check(epoch);
      final result = await repo.login(identifier: email, password: password);
      await _finish(result, epoch);
    });
  }

  Future<void> updateProfile({
    required String firstName,
    required String lastName,
    String? phone,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final epoch = _epoch;
    final updated = await repo.updateProfile(
      firstName: firstName,
      lastName: lastName,
      phone: phone,
    );
    _check(epoch);
    state = AuthState.authenticated(updated, sessionId: state.sessionId);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    await repo.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    // El backend incrementa session_version al cambiar la contraseña, revocando sesiones previas.
    await ref.read(secureStorageServiceProvider).clearAllPrivateData();
    await ref.read(googleSignInAdapterProvider).signOut();
    state = const AuthState.unauthenticated();
  }

  Future<bool> revokeSession(String sessionId) async {
    final repo = ref.read(authRepositoryProvider);
    await repo.revokeSession(sessionId);
    final currentId = state.sessionId ??
        await ref.read(secureStorageServiceProvider).readSessionId();
    final revokedCurrent = currentId != null && currentId == sessionId;
    if (revokedCurrent) {
      await ref.read(secureStorageServiceProvider).clearAllPrivateData();
      await ref.read(googleSignInAdapterProvider).signOut();
      state = const AuthState.unauthenticated();
    } else {
      ref.invalidate(authSessionsProvider);
    }
    return revokedCurrent;
  }

  Future<void> logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    _epoch++;
    _pending = null;
    final storage = ref.read(secureStorageServiceProvider);
    try {
      final token = await storage.readAccessToken();
      final repo = ref.read(authRepositoryProvider);
      final google = ref.read(googleSignInAdapterProvider);
      await storage.clearAllPrivateData();
      if (token != null && token.isNotEmpty) await repo.logout(bearer: token);
      await google.signOut();
    } finally {
      state = const AuthState.unauthenticated();
      _loggingOut = false;
    }
  }

  void setPendingRedirect(String? location) {
    if (state.status == AuthStatus.unauthenticated) {
      state = AuthState.unauthenticated(pendingRedirectLocation: location);
    }
  }

  Future<void> _handleExpiredSession() async {
    if (!state.isAuthenticated || _loggingOut) return;
    _epoch++;
    state = const AuthState.sessionExpired();
    try {
      await ref.read(secureStorageServiceProvider).clearAllPrivateData();
    } catch (_) {}
  }
}
