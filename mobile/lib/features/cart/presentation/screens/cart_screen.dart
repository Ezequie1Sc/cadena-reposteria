import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/localization/commerce_localizations.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/commerce/animated_price_text.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../catalog/domain/entities/catalog_models.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../../orders/presentation/widgets/orders_ui.dart';
import '../../domain/entities/cart_item.dart';
import '../providers/cart_provider.dart';

/// Mi carrito: lista editorial compacta con existencias reales de sucursal.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  /// Productos que se están retirando (animación de salida en curso).
  final Set<int> _leaving = {};

  Future<void> _remove(CartItem item) async {
    if (_leaving.contains(item.productId)) return;
    unawaited(HapticFeedback.lightImpact());
    final account = ref.read(authProvider).profile?.id;
    final notifier = ref.read(cartProvider.notifier);
    setState(() => _leaving.add(item.productId));
    if (!V5Motion.reduceMotion(context)) {
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    await notifier.removeItem(item.productId);
    if (!mounted) return;
    setState(() => _leaving.remove(item.productId));
    if (ref.read(authProvider).profile?.id != account) return;
    AppToast.show(
      context,
      type: AppToastType.removal,
      title: context.commerceText.removedProduct,
      actionLabel: context.commerceText.undo,
      duration: const Duration(seconds: 5),
      onAction: () {
        if (!mounted || ref.read(authProvider).profile?.id != account) return;
        final current = ref
            .read(branchCatalogProvider)
            .valueOrNull
            ?.where((p) => p.id == item.productId)
            .firstOrNull;
        if (current == null || current.stock < item.quantity) {
          AppToast.warning(
            context,
            'Stock insuficiente',
            'Vuelve al catálogo para consultar la disponibilidad.',
          );
          return;
        }
        unawaited(
          notifier.restoreRemovedItem(
            item.copyWith(unitPrice: current.price, maxStock: current.stock),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final catalog = ref.watch(branchCatalogProvider);
    final products = <int, BranchProduct>{
      for (final product in catalog.asData?.value ?? const <BranchProduct>[])
        product.id: product,
    };
    final subtotal = cart.items.fold(
      Money.zero,
      (sum, item) =>
          sum +
          (products[item.productId]?.price ?? item.unitPrice)
              .multiply(item.quantity),
    );
    final notifier = ref.read(cartProvider.notifier);

    final Widget body;
    if (cart.isEmpty) {
      body = const _EmptyCart(key: ValueKey('empty'));
    } else {
      body = Center(
        key: const ValueKey('items'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              V5Spacing.lg,
              0,
              V5Spacing.lg,
              V5Spacing.xl,
            ),
            children: [
              Text(
                '${cart.totalUnits} ${cart.totalUnits == 1 ? 'producto' : 'productos'}',
                style: V5Typography.caption.copyWith(
                  color: V5Colors.textSecondary(context),
                ),
              ),
              const SizedBox(height: V5Spacing.sm),
              for (final (index, item) in cart.items.indexed)
                _CartLine(
                  key: ValueKey(item.productId),
                  item: item,
                  product: products[item.productId],
                  catalogLoaded: catalog.hasValue,
                  leaving: _leaving.contains(item.productId),
                  showDivider: index < cart.items.length - 1,
                  onIncrement: (stock) {
                    unawaited(HapticFeedback.selectionClick());
                    unawaited(
                      notifier.updateQuantity(
                        item.productId,
                        item.quantity + 1,
                        stockLimit: stock,
                      ),
                    );
                  },
                  onDecrement: () {
                    unawaited(HapticFeedback.selectionClick());
                    if (item.quantity <= 1) {
                      unawaited(_remove(item));
                    } else {
                      unawaited(
                        notifier.updateQuantity(
                          item.productId,
                          item.quantity - 1,
                        ),
                      );
                    }
                  },
                  onRemove: () => _remove(item),
                ),
              if (catalog.hasError) ...[
                const SizedBox(height: V5Spacing.sm),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => ref.invalidate(branchCatalogProvider),
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                    label: const Text('Reintentar consulta de existencias'),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: OrdersTopBar(
        title: context.commerceText.cartTitle,
        showBack: false,
      ),
      bottomNavigationBar: AnimatedSwitcher(
        duration: V5Motion.resolve(context, V5Motion.medium),
        child: cart.isEmpty
            ? const SizedBox.shrink(key: ValueKey('none'))
            : _CheckoutBar(
                key: const ValueKey('bar'),
                subtotal: subtotal,
                onContinue: () => context.push(AppRoutes.checkout),
              ),
      ),
      body: AnimatedSwitcher(
        duration: V5Motion.resolve(context, V5Motion.medium),
        switchInCurve: V5Motion.decelerate,
        child: body,
      ),
    );
  }
}

class _CartLine extends StatelessWidget {
  const _CartLine({
    super.key,
    required this.item,
    required this.product,
    required this.catalogLoaded,
    required this.leaving,
    required this.showDivider,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
  });

  final CartItem item;
  final BranchProduct? product;
  final bool catalogLoaded;
  final bool leaving;
  final bool showDivider;
  final ValueChanged<int?> onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final stock = product?.stock;
    final price = product?.price ?? item.unitPrice;
    final availability = switch (stock) {
      null when catalogLoaded => 'No disponible en esta sucursal',
      0 => 'Agotado en esta sucursal',
      final count? when count < item.quantity =>
        'Disponibles en sucursal: $count',
      _ when price != item.unitPrice => 'Precio actualizado',
      _ => null,
    };
    final limit = stock ?? item.maxStock;
    final canIncrement = limit != null && item.quantity < limit;
    final duration = V5Motion.resolve(context, V5Motion.fast);
    final accent = OrderColors.accent(context);

    return AnimatedSize(
      duration: V5Motion.atLeastFrame(duration),
      curve: V5Motion.standard,
      child: AnimatedOpacity(
        duration: duration,
        opacity: leaving ? 0 : 1,
        child: leaving
            ? const SizedBox(width: double.infinity)
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppNetworkImage(
                          imageUrl: product?.imageUrl ?? item.imageUrl,
                          width: 68,
                          height: 68,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        const SizedBox(width: V5Spacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: V5Typography.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: V5Colors.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 4),
                              PriceText(
                                money: price,
                                style: V5Typography.body.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                              if (availability != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  availability,
                                  style: V5Typography.caption.copyWith(
                                    color: availability == 'Precio actualizado'
                                        ? V5Colors.textSecondary(context)
                                        : OrderColors.warning,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              QuantityStepper(
                                quantity: item.quantity,
                                canIncrement: canIncrement,
                                onIncrement: () => onIncrement(stock),
                                onDecrement: onDecrement,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Eliminar ${item.name}',
                          onPressed: onRemove,
                          icon: Icon(
                            LucideIcons.trash2,
                            size: 18,
                            color: V5Colors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showDivider)
                    Divider(height: 1, color: V5Colors.divider(context)),
                ],
              ),
      ),
    );
  }
}

/// Selector compacto «− n +» con la cifra animada.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.quantity,
    required this.canIncrement,
    required this.onIncrement,
    required this.onDecrement,
  });

  final int quantity;
  final bool canIncrement;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  @override
  Widget build(BuildContext context) {
    final fg = V5Colors.textPrimary(context);
    Widget button(IconData icon, String tip, VoidCallback? onTap) => SizedBox(
          width: 40,
          height: 36,
          child: IconButton(
            tooltip: tip,
            padding: EdgeInsets.zero,
            onPressed: onTap,
            icon: Icon(
              icon,
              size: 16,
              color: onTap == null ? fg.withValues(alpha: 0.3) : fg,
            ),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: OrderColors.surface(context),
        borderRadius: BorderRadius.circular(V5Radius.pill),
        border: Border.all(color: V5Colors.border(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(LucideIcons.minus, 'Disminuir cantidad', onDecrement),
          AnimatedSwitcher(
            duration: V5Motion.resolve(context, V5Motion.fast),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.35),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: SizedBox(
              key: ValueKey(quantity),
              width: 28,
              child: Text(
                '$quantity',
                textAlign: TextAlign.center,
                semanticsLabel: 'Cantidad $quantity',
                style: V5Typography.body.copyWith(
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ),
          button(
            LucideIcons.plus,
            'Aumentar cantidad',
            canIncrement ? onIncrement : null,
          ),
        ],
      ),
    );
  }
}

class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({
    super.key,
    required this.subtotal,
    required this.onContinue,
  });
  final Money subtotal;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final fg = V5Colors.textPrimary(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: OrderColors.background(context),
        border: Border(top: BorderSide(color: V5Colors.divider(context))),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                V5Spacing.lg,
                V5Spacing.md,
                V5Spacing.lg,
                V5Spacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: V5Spacing.sm,
                    children: [
                      Text(
                        'Subtotal',
                        style: V5Typography.body.copyWith(color: fg),
                      ),
                      AnimatedPriceText(
                        money: subtotal,
                        style: V5Typography.body.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V5Spacing.md),
                  V5PrimaryButton(
                    label: 'Continuar compra',
                    onPressed: onContinue,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          V5Spacing.xxl,
          V5Spacing.xxl,
          V5Spacing.xxl,
          V5Spacing.xxl + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.85, end: 1),
              duration: V5Motion.resolve(context, V5Motion.medium),
              curve: V5Motion.decelerate,
              builder: (_, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.09),
                ),
                child: Icon(LucideIcons.shoppingCart, size: 36, color: accent),
              ),
            ),
            const SizedBox(height: V5Spacing.xl),
            Text(
              'Tu carrito está vacío',
              textAlign: TextAlign.center,
              style: V5Typography.body.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: V5Colors.textPrimary(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Descubre nuestros productos artesanales',
              textAlign: TextAlign.center,
              style: V5Typography.caption.copyWith(
                fontSize: 14,
                color: V5Colors.textSecondary(context),
              ),
            ),
            const SizedBox(height: V5Spacing.xl),
            V5Pressable(
              child: FilledButton(
                onPressed: () => context.go(AppRoutes.catalog),
                style: FilledButton.styleFrom(
                  backgroundColor: V5Colors.burgundy,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Explorar productos',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
