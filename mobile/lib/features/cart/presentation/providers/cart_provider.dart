import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../catalog/domain/entities/catalog_models.dart';
import '../../domain/entities/cart_item.dart';

class CartState extends Equatable {
  const CartState({this.items = const []});

  final List<CartItem> items;

  bool get isEmpty => items.isEmpty;
  int get totalUnits => items.fold(0, (sum, item) => sum + item.quantity);
  Money get subtotal =>
      items.fold(Money.zero, (sum, item) => sum + item.lineTotal);

  List<Map<String, int>> toQuotePayload() => items
      .map((i) => {'producto_id': i.productId, 'cantidad': i.quantity})
      .toList();

  @override
  List<Object?> get props => [items];
}

final cartProvider =
    NotifierProvider<CartNotifier, CartState>(CartNotifier.new);

class CartNotifier extends Notifier<CartState> {
  static const _suffix = 'cart_v1';

  @override
  CartState build() {
    final userId = ref.watch(authProvider).profile?.id;
    if (userId == null) return const CartState();
    final raw =
        ref.watch(preferencesServiceProvider).readUserJson(userId, _suffix);
    if (raw == null || raw.isEmpty) return const CartState();
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(CartItem.fromJson)
          .where((i) => i.quantity > 0)
          .toList();
      return CartState(items: list);
    } catch (_) {
      return const CartState();
    }
  }

  Future<void> _persist(List<CartItem> items) async {
    state = CartState(items: items);
    final userId = ref.read(authProvider).profile?.id;
    if (userId == null) return;
    await ref.read(preferencesServiceProvider).writeUserJson(
          userId,
          _suffix,
          jsonEncode(items.map((e) => e.toJson()).toList()),
        );
  }

  Future<bool> addProduct(BranchProduct product, {int quantity = 1}) async {
    final next = List<CartItem>.from(state.items);
    final idx = next.indexWhere((i) => i.productId == product.id);
    final target = quantity + (idx >= 0 ? next[idx].quantity : 0);
    if (quantity <= 0 || target > product.stock) return false;
    if (idx >= 0) {
      next[idx] = next[idx].copyWith(
        quantity: target,
        unitPrice: product.price,
        maxStock: product.stock,
      );
    } else {
      next.add(CartItem.fromProduct(product, quantity: quantity));
    }
    await _persist(next);
    return true;
  }

  Future<void> updateQuantity(
    int productId,
    int quantity, {
    int? stockLimit,
  }) async {
    if (quantity <= 0) {
      await removeItem(productId);
      return;
    }
    final next = state.items.map((item) {
      if (item.productId != productId) return item;
      final limit = stockLimit ?? item.maxStock;
      if (quantity > item.quantity && (limit == null || quantity > limit)) {
        return item;
      }
      return item.copyWith(quantity: quantity, maxStock: stockLimit);
    }).toList();
    await _persist(next);
  }

  Future<void> removeItem(int productId) async {
    final next = state.items.where((i) => i.productId != productId).toList();
    await _persist(next);
  }

  Future<void> restoreRemovedItem(CartItem item) async {
    if (state.items.any((current) => current.productId == item.productId)) {
      return;
    }
    await _persist([...state.items, item]);
  }

  Future<void> clear() async {
    await _persist(const []);
  }
}
