import 'package:dulcegestion_mobile/shared/widgets/loading/app_skeletons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../cart/presentation/cart_feedback.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../../catalog/domain/entities/catalog_models.dart';
import '../../../home/presentation/widgets/home_product_card.dart';
import '../providers/favorites_provider.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favIds = ref.watch(favoritesProvider);
    final catalogAsync = ref.watch(branchCatalogProvider);
    final catalog = catalogAsync.valueOrNull ?? const [];
    // Con favoritos guardados y catálogo aún sin datos: skeleton, nunca el
    // estado vacío.
    final waiting = favIds.isNotEmpty &&
        catalogAsync.valueOrNull == null &&
        catalogAsync.isLoading;
    final favProducts = catalog.where((p) => favIds.contains(p.id)).toList();
    final categoryNames = {
      for (final c in ref.watch(categoriesProvider).valueOrNull ??
          const <CategoryItem>[])
        c.id: c.name,
    };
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
            child: waiting
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: ProductGridSkeleton(columns: columns),
                  )
                : favProducts.isEmpty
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
                          mainAxisExtent: HomeProductCard.extentFor(
                            (width -
                                    AppSpacing.lg * 2 -
                                    AppSpacing.md * (columns - 1)) /
                                columns,
                            scale,
                          ),
                        ),
                        itemCount: favProducts.length,
                        itemBuilder: (_, idx) {
                          final product = favProducts[idx];
                          return HomeProductCard(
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
                            category: categoryNames[product.categoryId],
                            soldOut: product.stock == 0,
                            onAddToCart: product.stock > 0
                                ? () =>
                                    addWithCartFeedback(context, ref, product)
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
