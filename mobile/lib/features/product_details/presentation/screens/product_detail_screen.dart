import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../shared/widgets/commerce/sold_out_overlay.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../cart/presentation/cart_feedback.dart';
import '../../../catalog/domain/entities/catalog_models.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../../favorites/presentation/providers/favorites_provider.dart';
import '../../../home/presentation/widgets/home_product_card.dart';
import '../../domain/product_recommendations.dart';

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
                    padding: const EdgeInsets.all(V5Spacing.lg),
                    child: AppNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.contain,
                      borderRadius: BorderRadius.circular(16),
                      memCacheWidth: 1440,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: V5Spacing.sm,
                right: V5Spacing.md,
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
                left: V5Spacing.lg,
                right: V5Spacing.lg,
                bottom: V5Spacing.lg,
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final panel = isDark ? theme.scaffoldBackgroundColor : V5Colors.homeCream;

    return Scaffold(
      backgroundColor: panel,
      body: detailAsync.when(
        loading: () => const Center(child: AppLoadingIndicator()),
        error: (err, _) => SafeArea(
          child: Column(
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.all(V5Spacing.sm),
                  child: _BackButton(),
                ),
              ),
              Expanded(
                child: AppErrorView(
                  message: AppErrorView.describe(err),
                  onRetry: () =>
                      ref.invalidate(productDetailProvider(widget.productId)),
                ),
              ),
            ],
          ),
        ),
        data: (product) => _buildDetail(context, product, panel),
      ),
    );
  }

  Widget _buildDetail(
    BuildContext context,
    BranchProduct product,
    Color panel,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final catalogAsync = ref.watch(branchCatalogProvider);
    final categories =
        ref.watch(categoriesProvider).valueOrNull ?? const <CategoryItem>[];
    final isFav = ref.watch(favoritesProvider).contains(product.id);

    // Inventario real de la sucursal activa. Mientras el catálogo carga o
    // falla, el estado es desconocido: no se muestra «Agotado».
    final catalog = catalogAsync.valueOrNull;
    final branchItem = catalog?.where((p) => p.id == product.id).firstOrNull;
    final soldOut = branchItem != null && branchItem.stock <= 0;
    final canBuy = branchItem != null && branchItem.stock > 0;
    final maxStock = canBuy ? branchItem.stock : 1;
    final quantity = _quantity.clamp(1, maxStock);
    final total = product.price.multiply(quantity);
    final categoryName = categories
        .where((c) => c.id == product.categoryId)
        .map((c) => c.name)
        .firstOrNull;
    final recommendations = catalog == null
        ? const <BranchProduct>[]
        : recommendProducts(
            product: product,
            catalog: catalog,
            categories: categories,
          );
    final hasImage =
        product.imageUrl != null && product.imageUrl!.trim().isNotEmpty;
    final imageHeight =
        (media.size.width * 0.95).clamp(240.0, media.size.height * 0.52);
    final textPrimary = V5Colors.textPrimary(context);
    final textSecondary = V5Colors.textSecondary(context);
    final accent = isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy;
    const overlap = 26.0;

    Widget photo = Stack(
      fit: StackFit.expand,
      children: [
        AppNetworkImage(
          imageUrl: product.imageUrl,
          borderRadius: BorderRadius.zero,
          memCacheWidth: 1080,
        ),
        SoldOutOverlay(visible: soldOut),
      ],
    );
    if (widget.heroTag != null) {
      photo = Hero(tag: widget.heroTag!, child: photo);
    }

    final description = product.description?.trim() ?? '';

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            // Un solo bloque: en una Column el panel se pinta sobre la foto.
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: imageHeight + overlap,
                    child: GestureDetector(
                      onTap: hasImage
                          ? () => _openImageViewer(
                                context,
                                product.imageUrl,
                                product.name,
                              )
                          : null,
                      child: photo,
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -overlap),
                    child: Container(
                      decoration: BoxDecoration(
                        color: panel,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(
                        V5Spacing.lg,
                        V5Spacing.lg + 2,
                        V5Spacing.lg,
                        V5Spacing.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            style: V5Typography.body.copyWith(
                              color: textPrimary,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          if (categoryName != null &&
                              categoryName.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              categoryName,
                              style: V5Typography.caption.copyWith(
                                color: textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                          const SizedBox(height: V5Spacing.md),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: product.price.format(),
                                          style: TextStyle(
                                            fontSize: 33,
                                            fontWeight: FontWeight.w800,
                                            color: accent,
                                            height: 1.1,
                                          ),
                                        ),
                                        TextSpan(
                                          text: ' MXN',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: V5Spacing.sm),
                              _QuantityPill(
                                quantity: quantity,
                                enabled: canBuy,
                                canDecrement: canBuy && quantity > 1,
                                canIncrement: canBuy && quantity < maxStock,
                                onDecrement: () =>
                                    setState(() => _quantity = quantity - 1),
                                onIncrement: () =>
                                    setState(() => _quantity = quantity + 1),
                              ),
                            ],
                          ),
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: V5Spacing.md),
                            Text(
                              description,
                              style: V5Typography.body.copyWith(
                                color: textSecondary,
                                fontSize: 14,
                                height: 1.5,
                              ),
                            ),
                          ],
                          if (recommendations.isNotEmpty) ...[
                            const SizedBox(height: V5Spacing.lg),
                            Divider(color: V5Colors.border(context), height: 1),
                            const SizedBox(height: V5Spacing.lg),
                            Semantics(
                              header: true,
                              child: Text(
                                'Combina tu antojo',
                                style: V5Typography.body.copyWith(
                                  color: textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: V5Spacing.md),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (recommendations.isNotEmpty)
                    Transform.translate(
                      offset: const Offset(0, -overlap),
                      child: _RecommendationsRail(products: recommendations),
                    ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(height: 92 + media.padding.bottom),
            ),
          ],
        ),
        Positioned(
          top: media.padding.top + 8,
          left: V5Spacing.md,
          right: V5Spacing.md,
          child: Row(
            children: [
              const _BackButton(),
              const Spacer(),
              ProductFavoriteButton(
                isFavorite: isFav,
                size: 40,
                onPressed: () =>
                    ref.read(favoritesProvider.notifier).toggle(product.id),
              ),
              if (hasImage) ...[
                const SizedBox(width: V5Spacing.sm),
                _CircleIconButton(
                  icon: LucideIcons.maximize2,
                  tooltip: 'Ampliar fotografía',
                  onPressed: () => _openImageViewer(
                    context,
                    product.imageUrl,
                    product.name,
                  ),
                ),
              ],
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _AddToCartBar(
            background: panel,
            label: soldOut ? 'Producto agotado' : 'Agregar al carrito',
            total: canBuy ? total.format() : null,
            totalKey: total.centavos,
            onPressed: canBuy
                ? () => addWithCartFeedback(
                      context,
                      ref,
                      product.copyWith(stock: branchItem.stock),
                      quantity: quantity,
                    )
                : null,
          ),
        ),
      ],
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: V5Colors.white,
      shape: const CircleBorder(),
      elevation: 1.5,
      shadowColor: Colors.black26,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 19, color: V5Colors.lightTextPrimary),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    return _CircleIconButton(
      icon: LucideIcons.arrowLeft,
      tooltip: 'Regresar',
      onPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      },
    );
  }
}

class _QuantityPill extends StatelessWidget {
  const _QuantityPill({
    required this.quantity,
    required this.enabled,
    required this.canDecrement,
    required this.canIncrement,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int quantity;
  final bool enabled;
  final bool canDecrement;
  final bool canIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark ? const Color(0xFF2A2326) : V5Colors.white;
    final fg = V5Colors.textPrimary(context);
    Widget button(IconData icon, String tip, bool on, VoidCallback cb) =>
        IconButton(
          tooltip: tip,
          onPressed: on ? cb : null,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
          iconSize: 16,
          color: fg,
          disabledColor: fg.withValues(alpha: 0.28),
          icon: Icon(icon),
        );

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: V5Colors.border(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button(
              LucideIcons.minus,
              'Disminuir cantidad',
              canDecrement,
              onDecrement,
            ),
            SizedBox(
              width: 24,
              child: Text(
                '$quantity',
                textAlign: TextAlign.center,
                semanticsLabel: 'Cantidad $quantity',
                style: V5Typography.body.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            button(
              LucideIcons.plus,
              'Aumentar cantidad',
              canIncrement,
              onIncrement,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddToCartBar extends StatelessWidget {
  const _AddToCartBar({
    required this.background,
    required this.label,
    required this.total,
    required this.totalKey,
    required this.onPressed,
  });

  final Color background;
  final String label;
  final String? total;
  final int totalKey;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color =
        enabled ? V5Colors.burgundy : V5Colors.burgundy.withValues(alpha: 0.38);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: V5Spacing.sm),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            V5Spacing.lg,
            V5Spacing.sm + 2,
            V5Spacing.lg,
            V5Spacing.xs,
          ),
          child: Semantics(
            button: true,
            enabled: enabled,
            label: total == null ? label : '$label, total $total',
            excludeSemantics: true,
            child: Material(
              color: color,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(18),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V5Spacing.lg,
                      vertical: V5Spacing.sm,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.shoppingBag,
                          size: 19,
                          color: V5Colors.white,
                        ),
                        const SizedBox(width: V5Spacing.sm),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: V5Typography.body.copyWith(
                              color: V5Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (total != null)
                          AnimatedSwitcher(
                            duration: V5Motion.resolve(
                              context,
                              const Duration(milliseconds: 180),
                            ),
                            child: Text(
                              total!,
                              key: ValueKey(totalKey),
                              style: V5Typography.body.copyWith(
                                color: V5Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecommendationsRail extends ConsumerWidget {
  const _RecommendationsRail({required this.products});

  final List<BranchProduct> products;

  static const double _cardWidth = 132;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy;
    return SizedBox(
      height: _cardWidth + 74 * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: V5Spacing.lg),
        itemCount: products.length,
        separatorBuilder: (_, __) => const SizedBox(width: V5Spacing.md),
        itemBuilder: (context, index) {
          final item = products[index];
          final tag = 'recommendation-product-${item.id}';
          return SizedBox(
            width: _cardWidth,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => context.push(
                AppRoutes.productDetail(item.id),
                extra: tag,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox.square(
                    dimension: _cardWidth,
                    child: Hero(
                      tag: tag,
                      child: AppNetworkImage(
                        imageUrl: item.imageUrl,
                        borderRadius: BorderRadius.circular(14),
                        memCacheWidth: 400,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: V5Typography.body.copyWith(
                      color: V5Colors.textPrimary(context),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.price.format(),
                          maxLines: 1,
                          style: V5Typography.body.copyWith(
                            color: accent,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ProductAddButton(
                        name: item.name,
                        size: 28,
                        onPressed: () =>
                            addWithCartFeedback(context, ref, item),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
