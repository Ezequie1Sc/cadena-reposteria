import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../branches/presentation/providers/branches_provider.dart';
import '../../../cart/presentation/cart_feedback.dart';
import '../../../catalog/domain/entities/catalog_models.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../../../favorites/presentation/providers/favorites_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../widgets/home_banner_carousel.dart';
import '../widgets/home_category_item.dart';
import '../widgets/home_product_card.dart';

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
    final isDark = theme.brightness == Brightness.dark;
    final profile = ref.watch(authProvider).profile;
    final activeBranch = ref.watch(activeBranchProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final catalogAsync = ref.watch(branchCatalogProvider);
    final favorites = ref.watch(favoritesProvider);
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final scale = media.textScaler.scale(14) / 14;
    final columns = scale >= 1.5 ? 1 : ((width - 32) / 156).floor().clamp(2, 5);
    final unreadNotifications =
        ref.watch(notificationsProvider).any((n) => !n.read);
    final hasActiveFilters = _onlyInStock || _sort != _HomeSort.featured;
    final background =
        isDark ? theme.scaffoldBackgroundColor : V5Colors.homeCream;
    const gutter = V5Spacing.lg;
    const gridSpacing = V5Spacing.md;
    final cardWidth =
        (width - gutter * 2 - gridSpacing * (columns - 1)) / columns;
    final cardExtent = HomeProductCard.extentFor(cardWidth, scale);
    final categoryNames = {
      for (final c in categoriesAsync.valueOrNull ?? const <CategoryItem>[])
        c.id: c.name,
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: _refresh,
              child: CustomScrollView(
                slivers: [
                  // Encabezado borgoña: solo ocupa la parte superior.
                  SliverToBoxAdapter(
                    child: _HomeHeader(
                      background: background,
                      topInset: media.padding.top,
                      greeting: profile != null && profile.firstName.isNotEmpty
                          ? '¡Hola, ${profile.firstName}!'
                          : '¡Hola! Bienvenido',
                      branchLabel: activeBranch != null
                          ? 'Sucursal ${activeBranch.name}'
                          : 'Seleccionar sucursal',
                      hasUnread: unreadNotifications,
                      hasActiveFilters: hasActiveFilters,
                      onFavorites: () => context.push(AppRoutes.favorites),
                      onNotifications: () =>
                          context.push(AppRoutes.notifications),
                      onBranches: () => context.push(AppRoutes.branches),
                      onSearch: () => context.go(AppRoutes.catalog),
                      onFilters: _openFilterSheet,
                    ),
                  ),

                  // Carrusel comercial + categorías fotográficas.
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          HomeBannerCarousel(
                            onTap: () => context.go(AppRoutes.catalog),
                          ),
                          const SizedBox(height: V5Spacing.xl),
                          _SectionHeader(
                            title: 'Categorías',
                            onAction: () => context.go(AppRoutes.catalog),
                          ),
                          const SizedBox(height: V5Spacing.md),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: HomeCategoryItem.size +
                          12 +
                          18 * scale.clamp(1.0, 2.0),
                      child: categoriesAsync.when(
                        loading: () => ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          padding:
                              const EdgeInsets.symmetric(horizontal: gutter),
                          itemCount: 5,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: V5Spacing.sm),
                          itemBuilder: (_, __) => const Align(
                            alignment: Alignment.topCenter,
                            child: CategoryItemSkeleton(
                              size: HomeCategoryItem.size,
                            ),
                          ),
                        ),
                        error: (_, __) => AppErrorView(
                          message: 'No se pudieron cargar las categorías.',
                          onRetry: () => ref.invalidate(categoriesProvider),
                        ),
                        data: (cats) => ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding:
                              const EdgeInsets.symmetric(horizontal: gutter),
                          itemCount: cats.length + 1,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: V5Spacing.sm),
                          itemBuilder: (_, idx) {
                            if (idx == 0) {
                              return HomeCategoryItem(
                                label: 'Todo',
                                imageAsset: AppAssets.categoryPhotoAll,
                                selected: _selectedCategoryId == null,
                                onTap: () =>
                                    setState(() => _selectedCategoryId = null),
                              );
                            }
                            final cat = cats[idx - 1];
                            return HomeCategoryItem(
                              label: cat.name,
                              imageAsset:
                                  AppAssets.categoryPhotoForName(cat.name),
                              selected: _selectedCategoryId == cat.id,
                              onTap: () =>
                                  setState(() => _selectedCategoryId = cat.id),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        gutter,
                        V5Spacing.lg,
                        gutter,
                        V5Spacing.md,
                      ),
                      child: _SectionHeader(
                        title: 'Descubre nuestros productos',
                        onAction: () => context.go(AppRoutes.catalog),
                      ),
                    ),
                  ),

                  // Productos reales de la sucursal.
                  catalogAsync.when(
                    loading: () => SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: gutter),
                      sliver: SliverToBoxAdapter(
                        child: ProductGridSkeleton(
                          columns: columns,
                          crossSpacing: gridSpacing,
                          mainSpacing: gridSpacing + 2,
                        ),
                      ),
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
                          gutter,
                          0,
                          gutter,
                          V5Spacing.xxl,
                        ),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            crossAxisSpacing: gridSpacing,
                            mainAxisSpacing: gridSpacing + 2,
                            mainAxisExtent: cardExtent,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (ctx, index) {
                              final product = preview[index];
                              return HomeProductCard(
                                key: ValueKey(product.id),
                                name: product.name,
                                price: product.price,
                                imageUrl: product.imageUrl,
                                heroTag: 'home-product-${product.id}',
                                category: categoryNames[product.categoryId],
                                soldOut: product.stock == 0,
                                isFavorite: favorites.contains(product.id),
                                onTap: () => context.push(
                                  AppRoutes.productDetail(product.id),
                                  extra: 'home-product-${product.id}',
                                ),
                                onToggleFavorite: () => ref
                                    .read(favoritesProvider.notifier)
                                    .toggle(product.id),
                                onAddToCart: product.stock > 0
                                    ? () => addWithCartFeedback(
                                          context,
                                          ref,
                                          product,
                                        )
                                    : null,
                              );
                            },
                            childCount: preview.length,
                          ),
                        ),
                      );
                    },
                  ),
                  // Espacio para que la barra flotante no cubra los últimos
                  // productos (MediaQuery incluye su altura y el SafeArea).
                  SliverToBoxAdapter(
                    child: SizedBox(height: media.padding.bottom),
                  ),
                ],
              ),
            ),
            // Franja de la barra de estado: evita que el contenido se
            // superponga con la hora y los iconos al desplazarse.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: media.padding.top,
              child: const IgnorePointer(
                child: ColoredBox(color: V5Colors.burgundy),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Encabezado borgoña con logotipo, accesos, saludo, sucursal y buscador.
/// Termina con una transición redondeada hacia el contenido crema.
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.background,
    required this.topInset,
    required this.greeting,
    required this.branchLabel,
    required this.hasUnread,
    required this.hasActiveFilters,
    required this.onFavorites,
    required this.onNotifications,
    required this.onBranches,
    required this.onSearch,
    required this.onFilters,
  });

  final Color background;
  final double topInset;
  final String greeting;
  final String branchLabel;
  final bool hasUnread;
  final bool hasActiveFilters;
  final VoidCallback onFavorites;
  final VoidCallback onNotifications;
  final VoidCallback onBranches;
  final VoidCallback onSearch;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    const white = V5Colors.white;
    final muted = white.withValues(alpha: 0.82);

    Widget action({
      required String tooltip,
      required Widget icon,
      required VoidCallback onPressed,
    }) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: icon,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
        );

    return ColoredBox(
      color: V5Colors.burgundy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              V5Spacing.lg,
              math.max(topInset + 10, 32),
              V5Spacing.sm,
              0,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: V5Wordmark(height: 26, color: white),
                  ),
                ),
                action(
                  tooltip: 'Favoritos',
                  onPressed: onFavorites,
                  icon: const Icon(LucideIcons.heart, size: 21, color: white),
                ),
                action(
                  tooltip: 'Notificaciones',
                  onPressed: onNotifications,
                  icon: NotificationBadge(
                    hasUnread: hasUnread,
                    child: const Icon(LucideIcons.bell, size: 21, color: white),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              V5Spacing.lg,
              V5Spacing.md,
              V5Spacing.lg,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        greeting,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: V5Typography.screenTitle.copyWith(
                          color: white,
                          fontSize: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const _WavingHand(),
                  ],
                ),
                const SizedBox(height: V5Spacing.xs),
                Semantics(
                  button: true,
                  label: '$branchLabel. Cambiar sucursal',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: onBranches,
                    borderRadius: V5Radius.borderPill,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.mapPin, size: 14, color: muted),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              branchLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V5Typography.caption.copyWith(
                                color: muted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.chevronDown,
                            size: 14,
                            color: muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: V5Spacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Buscar productos',
                        excludeSemantics: true,
                        child: Material(
                          color: white,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            onTap: onSearch,
                            borderRadius: BorderRadius.circular(16),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: V5Spacing.lg,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      LucideIcons.search,
                                      size: 19,
                                      color: V5Colors.burgundy,
                                    ),
                                    const SizedBox(width: V5Spacing.sm + 2),
                                    Expanded(
                                      child: Text(
                                        '¿Qué se te antoja hoy?',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: V5Typography.body.copyWith(
                                          color: V5Colors.lightTextMuted,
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
                    const SizedBox(width: V5Spacing.sm + 2),
                    Material(
                      color: hasActiveFilters
                          ? white
                          : white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                      child: IconButton(
                        tooltip: 'Filtrar productos',
                        onPressed: onFilters,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        icon: Icon(
                          LucideIcons.slidersHorizontal,
                          size: 20,
                          color: hasActiveFilters ? V5Colors.burgundy : white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: V5Spacing.xl),
          // Transición redondeada hacia el contenido.
          Container(
            height: 24,
            decoration: BoxDecoration(
              color: background,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.onAction});

  final String title;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: V5Typography.body.copyWith(
              color: V5Colors.textPrimary(context),
              fontWeight: FontWeight.w700,
              fontSize: 17,
            ),
          ),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor:
                isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy,
            padding: const EdgeInsets.symmetric(horizontal: V5Spacing.sm),
            textStyle:
                V5Typography.caption.copyWith(fontWeight: FontWeight.w600),
          ),
          child: const Text('Ver todo'),
        ),
      ],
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
