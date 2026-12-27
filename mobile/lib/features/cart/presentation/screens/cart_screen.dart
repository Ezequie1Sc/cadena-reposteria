import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/localization/commerce_localizations.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_durations.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/cards/app_cards.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../catalog/domain/entities/catalog_models.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../providers/cart_provider.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final catalog = ref.watch(branchCatalogProvider);
    final products = <int, BranchProduct>{
      for (final product in catalog.asData?.value ?? const <BranchProduct>[])
        product.id: product,
    };
    final theme = Theme.of(context);
    final subtotal = cart.items.fold(
      Money.zero,
      (sum, item) =>
          sum +
          (products[item.productId]?.price ?? item.unitPrice)
              .multiply(item.quantity),
    );

    return Scaffold(
      appBar: AppHeader(showBack: false, title: context.commerceText.cartTitle),
      bottomNavigationBar: cart.isEmpty
          ? null
          : AppStickyActionBar(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OverflowBar(
                        alignment: MainAxisAlignment.spaceBetween,
                        spacing: AppSpacing.sm,
                        children: [
                          Text(
                            context.commerceText.estimatedSubtotal,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: AppDurations.resolve(
                              context,
                              AppDurations.micro,
                            ),
                            child: PriceText(
                              key: ValueKey(subtotal),
                              money: subtotal,
                              includeCurrencyCode: true,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.commerceText.quoteDeliveryHint,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppPrimaryButton(
                        label: context.commerceText.cartContinue,
                        icon: LucideIcons.arrowRight,
                        onPressed: () => context.push(AppRoutes.checkout),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      body: cart.isEmpty
          ? AppEmptyState(
              icon: LucideIcons.shoppingBag,
              illustrationAsset: AppAssets.chefEmptyCart,
              title: 'Tu carrito está vacío',
              message:
                  'Explora nuestros pasteles, panadería y postres artesanales disponibles en sucursal.',
              actionLabel: 'Explorar catálogo',
              onAction: () => context.go(AppRoutes.catalog),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  itemCount: cart.items.length + 2,
                  separatorBuilder: (_, index) => SizedBox(
                    height: index == 0 ? AppSpacing.sm : AppSpacing.md,
                  ),
                  itemBuilder: (_, index) {
                    if (index == 0) {
                      return Text(
                        '${cart.totalUnits} ${cart.totalUnits == 1 ? 'producto' : 'productos'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.dulce.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    }
                    if (index == cart.items.length + 1) {
                      if (!catalog.hasError) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Divider(),
                          TextButton(
                            onPressed: () =>
                                ref.invalidate(branchCatalogProvider),
                            child: const Text(
                              'Reintentar consulta de existencias',
                            ),
                          ),
                        ],
                      );
                    }
                    final item = cart.items[index - 1];
                    final product = products[item.productId];
                    final stock = product?.stock;
                    final price = product?.price ?? item.unitPrice;
                    final availability = switch (stock) {
                      null when catalog.hasValue =>
                        'No disponible en esta sucursal',
                      0 => 'Agotado en esta sucursal',
                      final count? when count < item.quantity =>
                        'Disponibles en sucursal: $count',
                      _ when price != item.unitPrice => 'Precio actualizado',
                      _ => null,
                    };
                    final notifier = ref.read(cartProvider.notifier);
                    return CartItemCard(
                      key: ValueKey(item.productId),
                      name: item.name,
                      unitPrice: price,
                      quantity: item.quantity,
                      imageUrl: product?.imageUrl ?? item.imageUrl,
                      maxStock: stock ?? item.quantity,
                      availability: availability,
                      onIncrement: () => notifier.updateQuantity(
                        item.productId,
                        item.quantity + 1,
                        stockLimit: stock,
                      ),
                      onDecrement: () => notifier.updateQuantity(
                        item.productId,
                        item.quantity - 1,
                      ),
                      onRemove: () async {
                        final account = ref.read(authProvider).profile?.id;
                        await notifier.removeItem(item.productId);
                        if (!context.mounted ||
                            ref.read(authProvider).profile?.id != account) {
                          return;
                        }
                        AppToast.show(
                          context,
                          type: AppToastType.removal,
                          title: context.commerceText.removedProduct,
                          actionLabel: context.commerceText.undo,
                          duration: const Duration(seconds: 5),
                          onAction: () {
                            if (context.mounted &&
                                ref.read(authProvider).profile?.id == account) {
                              final current = ref
                                  .read(branchCatalogProvider)
                                  .valueOrNull
                                  ?.where((p) => p.id == item.productId)
                                  .firstOrNull;
                              if (current == null ||
                                  current.stock < item.quantity) {
                                AppToast.warning(
                                  context,
                                  'Stock insuficiente',
                                  'Vuelve al catálogo para consultar la disponibilidad.',
                                );
                                return;
                              }
                              unawaited(
                                notifier.restoreRemovedItem(
                                  item.copyWith(
                                    unitPrice: current.price,
                                    maxStock: current.stock,
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ),
    );
  }
}
