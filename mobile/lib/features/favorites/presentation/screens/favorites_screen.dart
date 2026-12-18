import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/cards/app_cards.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../cart/presentation/cart_feedback.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../providers/favorites_provider.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favIds = ref.watch(favoritesProvider);
    final catalog = ref.watch(branchCatalogProvider).valueOrNull ?? const [];
    final favProducts = catalog.where((p) => favIds.contains(p.id)).toList();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = MediaQuery.sizeOf(context).width;
    final columns = scale >= 1.5 ? 1 : ((width - 32) / 148).floor().clamp(1, 4);

    return Scaffold(
      appBar: const AppHeader(title: 'Favoritos'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.dulce.creamSurface,
                borderRadius: AppRadius.borderMd,
                border: Border.all(color: context.dulce.border),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.smartphone,
                    size: 16,
                    color: context.dulce.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Guardados en este dispositivo.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: favProducts.isEmpty
                ? AppEmptyState(
                    icon: LucideIcons.heart,
                    illustrationAsset: AppAssets.chefEmptyFavorites,
                    title: 'Sin favoritos todavía',
                    message:
                        'Marca tus postres preferidos con el corazón para encontrarlos más rápido.',
                    actionLabel: 'Explorar catálogo',
                    onAction: () => context.go(AppRoutes.catalog),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: AppSpacing.md,
                      mainAxisSpacing: AppSpacing.md,
                      mainAxisExtent: 158 + 70 * scale,
                    ),
                    itemCount: favProducts.length,
                    itemBuilder: (_, idx) {
                      final product = favProducts[idx];
                      return ProductCard(
                        key: ValueKey(product.id),
                        name: product.name,
                        price: product.price,
                        imageUrl: product.imageUrl,
                        isFavorite: true,
                        heroTag: 'favorites-product-${product.id}',
                        onTap: () => context.push(
                          AppRoutes.productDetail(product.id),
                          extra: 'favorites-product-${product.id}',
                        ),
                        onToggleFavorite: () => ref
                            .read(favoritesProvider.notifier)
                            .toggle(product.id),
                        stockBadge: product.stock == 0 ? 'Agotado' : null,
                        onAddToCart: product.stock > 0
                            ? () => addWithCartFeedback(context, ref, product)
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
