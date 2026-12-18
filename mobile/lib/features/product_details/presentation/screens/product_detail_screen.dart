import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/app_durations.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_shadows.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../cart/presentation/cart_feedback.dart';
import '../../../catalog/domain/entities/catalog_models.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../../favorites/presentation/providers/favorites_provider.dart';

class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({super.key, this.heroTag, required this.productId});
  final int productId;
  final String? heroTag;

  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  int _quantity = 1;

  void _openImageViewer(BuildContext context, String? imageUrl, String title) {
    if (imageUrl == null || imageUrl.trim().isEmpty) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.90),
      builder: (dialogContext) => Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 3.5,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: AppNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.contain,
                      borderRadius: AppRadius.borderLg,
                      memCacheWidth: 1440,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: AppSpacing.sm,
                right: AppSpacing.md,
                child: IconButton.filled(
                  tooltip: 'Cerrar vista ampliada',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ),
              Positioned(
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                bottom: AppSpacing.lg,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(dialogContext)
                      .textTheme
                      .titleSmall
                      ?.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(productDetailProvider(widget.productId));
    final categories =
        ref.watch(categoriesProvider).valueOrNull ?? const <CategoryItem>[];
    final favorites = ref.watch(favoritesProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: const AppHeader(title: 'Detalle del producto'),
      body: detailAsync.when(
        loading: () => const Center(child: AppLoadingIndicator()),
        error: (err, _) => AppErrorView(
          message: AppErrorView.describe(err),
          onRetry: () =>
              ref.invalidate(productDetailProvider(widget.productId)),
        ),
        data: (product) {
          final isFav = favorites.contains(product.id);
          final maxStock = product.stock > 0 ? product.stock : 1;
          final quantity = _quantity.clamp(1, maxStock);
          final total = product.price.multiply(quantity);
          final categoryName = product.categoryId == null
              ? null
              : categories
                  .where((c) => c.id == product.categoryId)
                  .map((c) => c.name)
                  .firstOrNull;
          final galleryHeight =
              (MediaQuery.sizeOf(context).height * 0.34).clamp(210.0, 320.0);
          final hasImage =
              product.imageUrl != null && product.imageUrl!.trim().isNotEmpty;

          return Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.xxl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            children: [
                              GestureDetector(
                                onTap: hasImage
                                    ? () => _openImageViewer(
                                          context,
                                          product.imageUrl,
                                          product.name,
                                        )
                                    : null,
                                child: ProductImageGallery(
                                  height: galleryHeight,
                                  images: [product.imageUrl],
                                  heroTag: widget.heroTag,
                                ),
                              ),
                              Positioned(
                                top: 12,
                                right: 12,
                                child: Material(
                                  color: cs.surface.withValues(alpha: 0.94),
                                  elevation: 2,
                                  shadowColor: const Color(0x266D0D1A),
                                  shape: const CircleBorder(),
                                  child: SizedBox(
                                    width: 42,
                                    height: 42,
                                    child: FavoriteButton(
                                      isFavorite: isFav,
                                      onToggle: () => ref
                                          .read(favoritesProvider.notifier)
                                          .toggle(product.id),
                                    ),
                                  ),
                                ),
                              ),
                              if (hasImage)
                                Positioned(
                                  right: 12,
                                  bottom: 12,
                                  child: Material(
                                    color: Colors.black.withValues(alpha: 0.52),
                                    borderRadius: AppRadius.borderPill,
                                    child: InkWell(
                                      borderRadius: AppRadius.borderPill,
                                      onTap: () => _openImageViewer(
                                        context,
                                        product.imageUrl,
                                        product.name,
                                      ),
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              LucideIcons.zoomIn,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                            SizedBox(width: 4),
                                            Text(
                                              'Ampliar',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          if (categoryName != null &&
                              categoryName.trim().isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: context.dulce.activePill,
                                borderRadius: AppRadius.borderPill,
                              ),
                              child: Text(
                                categoryName,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs + 2),
                          ],
                          Text(
                            product.name,
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: cs.primary,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.md,
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              PriceText(
                                money: product.price,
                                includeCurrencyCode: true,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              StockIndicator(availableStock: product.stock),
                            ],
                          ),
                          if (product.description != null &&
                              product.description!.trim().isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.lg),
                            Text(
                              'Descripción',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              product.description!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: context.dulce.textSecondary,
                                height: 1.55,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm + 2,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: AppRadius.borderLg,
                              border: Border.all(color: context.dulce.border),
                              boxShadow: isDark
                                  ? AppShadows.cardDark
                                  : AppShadows.cardLight,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Cantidad',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (product.stock > 0)
                                        Text(
                                          'Máximo ${product.stock} disponibles',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: context.dulce.textSecondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                AppQuantitySelector(
                                  quantity: quantity,
                                  maxQuantity: maxStock,
                                  onDecrement: () {
                                    if (quantity > 1) {
                                      setState(() => _quantity = quantity - 1);
                                    }
                                  },
                                  onIncrement: () {
                                    if (quantity < maxStock) {
                                      setState(() => _quantity = quantity + 1);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          if (product.sku.trim().isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.lg),
                            Row(
                              children: [
                                Icon(
                                  LucideIcons.tag,
                                  size: 13,
                                  color: context.dulce.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Referencia: ${product.sku}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: context.dulce.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              AppStickyActionBar(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final price = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Total',
                          style: theme.textTheme.bodySmall,
                        ),
                        AnimatedSwitcher(
                          duration: AppDurations.resolve(
                            context,
                            AppDurations.micro,
                          ),
                          child: PriceText(
                            key: ValueKey(total.centavos),
                            money: total,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    );
                    final add = AppPrimaryButton(
                      label: product.stock > 0
                          ? 'Agregar al carrito'
                          : 'Sin existencias',
                      icon: LucideIcons.shoppingBag,
                      onPressed: product.stock > 0
                          ? () async {
                              await addWithCartFeedback(
                                context,
                                ref,
                                product,
                                quantity: quantity,
                              );
                            }
                          : null,
                    );
                    if (box.maxWidth < 325 ||
                        MediaQuery.textScalerOf(context).scale(14) > 20) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [price, const SizedBox(height: 8), add],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: price),
                        const SizedBox(width: 12),
                        Flexible(flex: 2, child: add),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
