import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Favoritos locales aislados por cuenta de cliente (el backend V3.2 no expone sincronización remota).
final favoritesProvider = NotifierProvider<FavoritesNotifier, Set<int>>(
  FavoritesNotifier.new,
);

class FavoritesNotifier extends Notifier<Set<int>> {
  static const _suffix = 'favorites_v1';

  @override
  Set<int> build() {
    final userId = ref.watch(authProvider).profile?.id;
    if (userId == null) return const {};
    final raw =
        ref.watch(preferencesServiceProvider).readUserJson(userId, _suffix);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => (e as num).toInt()).toSet();
    } catch (_) {
      return const {};
    }
  }

  Future<void> toggle(int productId) async {
    final userId = ref.read(authProvider).profile?.id;
    if (userId == null) return;
    final previous = state;
    final next = Set<int>.from(previous);
    if (!next.add(productId)) {
      next.remove(productId);
    }
    state = next;
    try {
      final saved = await ref
          .read(preferencesServiceProvider)
          .writeUserJson(userId, _suffix, jsonEncode(next.toList()));
      if (!saved) throw StateError('No se guardaron los favoritos.');
    } catch (_) {
      if (identical(state, next)) state = previous;
      rethrow;
    }
  }

  bool isFavorite(int productId) => state.contains(productId);
}
