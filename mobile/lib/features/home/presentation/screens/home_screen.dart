import 'dart:math' as math;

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
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../branches/presentation/providers/branches_provider.dart';
import '../../../cart/presentation/cart_feedback.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../../favorites/presentation/providers/favorites_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';

enum _HomeSort { featured, priceAsc, priceDesc }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int? _selectedCategoryId;
  bool _onlyInStock = false;
  _HomeSort _sort = _HomeSort.featured;

  Future<void> _refresh() async {
    ref.invalidate(branchesProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(branchCatalogProvider);
  }

  Future<void> _openFilterSheet() async {
    var localOnlyInStock = _onlyInStock;
    var localSort = _sort;

    await AppBottomSheet.show<void>(
      context: context,
      title: 'Filtrar productos',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Solo productos disponibles'),
              subtitle: const Text('Ocultar agotados en la sucursal actual'),
              value: localOnlyInStock,
              onChanged: (v) => setSheetState(() => localOnlyInStock = v),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppRadioTile<_HomeSort>(
              value: _HomeSort.featured,
              groupValue: localSort,
              title: 'Orden recomendado',
              onChanged: (v) => setSheetState(() => localSort = v),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppRadioTile<_HomeSort>(
              value: _HomeSort.priceAsc,
              groupValue: localSort,
              title: 'Menor a mayor precio',
              onChanged: (v) => setSheetState(() => localSort = v),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppRadioTile<_HomeSort>(
              value: _HomeSort.priceDesc,
              groupValue: localSort,
              title: 'Mayor a menor precio',
              onChanged: (v) => setSheetState(() => localSort = v),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () {
                setState(() {
                  _onlyInStock = localOnlyInStock;
                  _sort = localSort;
                });
                Navigator.of(ctx).pop();
              },
              child: const Text('Aplicar filtros'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final profile = ref.watch(authProvider).profile;
    final activeBranch = ref.watch(activeBranchProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final catalogAsync = ref.watch(branchCatalogProvider);
    final favorites = ref.watch(favoritesProvider);
    final width = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final columns = scale >= 1.5 ? 1 : ((width - 32) / 156).floor().clamp(2, 5);
    final unreadNotifications =
        ref.watch(notificationsProvider).any((n) => !n.read);
    final hasActiveFilters = _onlyInStock || _sort != _HomeSort.featured;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            slivers: [
              // Encabezado editorial claro — limpio, luminoso y con fotografía protagonista
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Barra superior: wordmark oficial + accesos rápidos circulares
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: AppSvgAsset(
                                isDark
                                    ? AppAssets.logoInverse
                                    : AppAssets.logoWordmark,
                                height: 32,
                                semanticsLabel: 'DulceGestión',
                              ),
                            ),
                          ),
                          Material(
                            color: cs.surface,
                            shape: CircleBorder(
                              side: BorderSide(color: context.dulce.border),
                            ),
                            child: IconButton(
                              tooltip: 'Favoritos',
                              onPressed: () =>
                                  context.push(AppRoutes.favorites),
                              icon: AppSvgAsset(
                                AppAssets.navFavorites,
                                width: 20,
                                height: 20,
                                color: cs.primary,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Material(
                            color: cs.surface,
                            shape: CircleBorder(
                              side: BorderSide(color: context.dulce.border),
                            ),
                            child: IconButton(
                              tooltip: 'Notificaciones',
                              onPressed: () =>
                                  context.push(AppRoutes.notifications),
                              icon: NotificationBadge(
                                hasUnread: unreadNotifications,
                                child: Icon(
                                  LucideIcons.bell,
                                  color: cs.primary,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Saludo editorial limpio (sin mascota en Home)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  profile != null &&
                                          profile.firstName.isNotEmpty
                                      ? '¡Hola, ${profile.firstName}!'
                                      : '¡Hola! Bienvenido',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      theme.textTheme.headlineMedium?.copyWith(
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const _WavingHand(),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Descubre postres artesanales para cada ocasión.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: context.dulce.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm + 4),

                      // Selector de sucursal tipo píldora sutil
                      InkWell(
                        onTap: () => context.push(AppRoutes.branches),
                        borderRadius: AppRadius.borderPill,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: AppRadius.borderPill,
                            border: Border.all(color: context.dulce.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.mapPin,
                                size: 14,
                                color: cs.primary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  activeBranch != null
                                      ? 'Sucursal: ${activeBranch.name}'
                                      : 'Seleccionar sucursal',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    letterSpacing: 0.1,
                                    color: cs.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                LucideIcons.chevronDown,
                                size: 14,
                                color: cs.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md + 2),

                      // Buscador píldora claro + botón independiente de filtros
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => context.go(AppRoutes.catalog),
                              borderRadius: AppRadius.borderPill,
                              child: Container(
                                height: 50,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                decoration: BoxDecoration(
                                  color: context.dulce.searchFill,
                                  borderRadius: AppRadius.borderPill,
                                  border: Border.all(
                                    color: context.dulce.border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.search,
                                      size: 19,
                                      color: cs.primary,
                                    ),
                                    const SizedBox(width: AppSpacing.sm + 2),
                                    Expanded(
                                      child: Text(
                                        'Busca tu postre favorito',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          color: context.dulce.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm + 2),
                          Material(
                            color: hasActiveFilters
                                ? cs.primary
                                : context.dulce.searchFill,
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.borderLg,
                              side: BorderSide(
                                color: hasActiveFilters
                                    ? cs.primary
                                    : context.dulce.border,
                              ),
                            ),
                            child: IconButton(
                              tooltip: 'Filtrar productos',
                              onPressed: _openFilterSheet,
                              constraints: const BoxConstraints(
                                minWidth: 50,
                                minHeight: 50,
                              ),
                              icon: AppSvgAsset(
                                AppAssets.actionFilter,
                                width: 20,
                                height: 20,
                                color: hasActiveFilters
                                    ? cs.onPrimary
                                    : cs.primary,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Carrusel editorial fotográfico + Categorías circulares
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BannerCarousel(
                        onExplore: () => context.go(AppRoutes.catalog),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      AppSectionHeader(
                        title: '¿Qué se te antoja?',
                        actionLabel: 'Ver todo',
                        onAction: () => context.go(AppRoutes.catalog),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      categoriesAsync.when(
                        loading: () => SizedBox(
                          height: 46,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: 4,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: AppSpacing.sm),
                            itemBuilder: (_, __) => const ShimmerBox(
                              width: 108,
                              height: 42,
                              borderRadius: AppRadius.borderPill,
                            ),
                          ),
                        ),
                        error: (_, __) => AppErrorView(
                          message: 'No se pudieron cargar las categorías.',
                          onRetry: () => ref.invalidate(categoriesProvider),
                        ),
                        data: (cats) => SizedBox(
                          height: 46 + (scale - 1).clamp(0.0, 1.5) * 20,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: cats.length + 1,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: AppSpacing.sm),
                            itemBuilder: (_, idx) {
                              if (idx == 0) {
                                return Center(
                                  child: CategoryCard(
                                    label: 'Todos',
                                    iconAsset: AppAssets.categoryAll,
                                    selected: _selectedCategoryId == null,
                                    onTap: () => setState(
                                      () => _selectedCategoryId = null,
                                    ),
                                  ),
                                );
                              }
                              final cat = cats[idx - 1];
                              return Center(
                                child: CategoryCard(
                                  label: cat.name,
                                  iconAsset:
                                      AppAssets.categoryIconForName(cat.name),
                                  selected: _selectedCategoryId == cat.id,
                                  onTap: () => setState(
                                    () => _selectedCategoryId = cat.id,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      AppSectionHeader(
                        title: 'Descubre nuestros productos',
                        actionLabel: 'Ver todo',
                        onAction: () => context.go(AppRoutes.catalog),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                  ),
                ),
              ),

              // Productos reales de la sucursal
              catalogAsync.when(
                loading: () => const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  sliver: SliverToBoxAdapter(child: CatalogSkeleton()),
                ),
                error: (err, _) => SliverToBoxAdapter(
                  child: AppErrorView(
                    message: AppErrorView.describe(err),
                    onRetry: _refresh,
                  ),
                ),
                data: (items) {
                  final filtered = items.where((p) {
                    final matchesCat = _selectedCategoryId == null ||
                        p.categoryId == _selectedCategoryId;
                    final matchesStock = !_onlyInStock || p.stock > 0;
                    return matchesCat && matchesStock;
                  }).toList();

                  switch (_sort) {
                    case _HomeSort.priceAsc:
                      filtered.sort((a, b) => a.price.compareTo(b.price));
                    case _HomeSort.priceDesc:
                      filtered.sort((a, b) => b.price.compareTo(a.price));
                    case _HomeSort.featured:
                      break;
                  }

                  if (filtered.isEmpty) {
                    return const SliverToBoxAdapter(
                      child: AppEmptyState(
                        icon: LucideIcons.cake,
                        illustrationAsset: AppAssets.chefSearch,
                        title: 'Sin productos disponibles',
                        message:
                            'No hay postres con existencias para los filtros seleccionados en esta sucursal.',
                      ),
                    );
                  }

                  final preview = filtered.take(8).toList();
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.lg,
                      AppSpacing.xxl,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: AppSpacing.md,
                        mainAxisSpacing: AppSpacing.md + 2,
                        mainAxisExtent: 192 + 68 * scale,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (ctx, index) {
                          final product = preview[index];
                          return FeaturedProductCard(
                            name: product.name,
                            price: product.price,
                            imageUrl: product.imageUrl,
                            heroTag: 'home-product-${product.id}',
                            key: ValueKey(product.id),
                            stockBadge: product.stock == 0 ? 'Agotado' : null,
                            isFavorite: favorites.contains(product.id),
                            onTap: () => context.push(
                              AppRoutes.productDetail(product.id),
                              extra: 'home-product-${product.id}',
                            ),
                            onToggleFavorite: () => ref
                                .read(favoritesProvider.notifier)
                                .toggle(product.id),
                            onAddToCart: product.stock > 0
                                ? () =>
                                    addWithCartFeedback(context, ref, product)
                                : null,
                          );
                        },
                        childCount: preview.length,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mano saludando con animación sutil que respeta la preferencia de reducción de movimiento.
class _WavingHand extends StatefulWidget {
  const _WavingHand();

  @override
  State<_WavingHand> createState() => _WavingHandState();
}

class _WavingHandState extends State<_WavingHand>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) {
        final angle = math.sin(_controller.value * math.pi * 2) * 0.16;
        return Transform.rotate(
          angle: angle,
          alignment: Alignment.bottomCenter,
          child: child,
        );
      },
      child: const Text(
        '👋',
        style: TextStyle(fontSize: 18),
        semanticsLabel: '',
      ),
    );
  }
}
