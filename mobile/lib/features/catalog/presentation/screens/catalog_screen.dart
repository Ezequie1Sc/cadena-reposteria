import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_durations.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../cart/presentation/cart_feedback.dart';
import '../../../favorites/presentation/providers/favorites_provider.dart';
import '../../../home/presentation/widgets/home_category_item.dart';
import '../../../home/presentation/widgets/home_product_card.dart';
import '../../domain/entities/catalog_models.dart';
import '../providers/catalog_provider.dart';

enum _CatalogSort { defaultOrder, priceAsc, priceDesc, nameAsc }

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  static const int _pageSize = 12;

  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  String _query = '';
  int? _categoryId;
  bool _onlyInStock = false;
  int _visibleCount = _pageSize;
  _CatalogSort _sort = _CatalogSort.defaultOrder;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(AppDurations.searchDebounce, () {
      if (mounted) {
        setState(() {
          _query = value.trim().toLowerCase();
          _visibleCount = _pageSize;
        });
      }
    });
  }

  Future<void> _openFilterSheet() async {
    var localSort = _sort;
    var localOnlyInStock = _onlyInStock;

    await AppBottomSheet.show<void>(
      context: context,
      title: 'Filtros y orden',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Solo con existencias'),
              subtitle: const Text('Mostrar únicamente productos disponibles'),
              value: localOnlyInStock,
              onChanged: (v) => setSheetState(() => localOnlyInStock = v),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppRadioTile<_CatalogSort>(
              value: _CatalogSort.defaultOrder,
              groupValue: localSort,
              title: 'Orden recomendado',
              onChanged: (v) => setSheetState(() => localSort = v),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppRadioTile<_CatalogSort>(
              value: _CatalogSort.priceAsc,
              groupValue: localSort,
              title: 'Menor a mayor precio',
              onChanged: (v) => setSheetState(() => localSort = v),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppRadioTile<_CatalogSort>(
              value: _CatalogSort.priceDesc,
              groupValue: localSort,
              title: 'Mayor a menor precio',
              onChanged: (v) => setSheetState(() => localSort = v),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppRadioTile<_CatalogSort>(
              value: _CatalogSort.nameAsc,
              groupValue: localSort,
              title: 'Alfabético (A–Z)',
              onChanged: (v) => setSheetState(() => localSort = v),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppPrimaryButton(
              label: 'Aplicar',
              onPressed: () {
                setState(() {
                  _sort = localSort;
                  _onlyInStock = localOnlyInStock;
                  _visibleCount = _pageSize;
                });
                Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final categoriesAsync = ref.watch(categoriesProvider);
    final catalogAsync = ref.watch(branchCatalogProvider);
    final favorites = ref.watch(favoritesProvider);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = MediaQuery.sizeOf(context).width;
    final columns = scale >= 1.5 ? 1 : ((width - 32) / 156).floor().clamp(2, 5);
    final hasActiveFilters = _onlyInStock || _sort != _CatalogSort.defaultOrder;
    final categoryNames = {
      for (final c in categoriesAsync.valueOrNull ?? const <CategoryItem>[])
        c.id: c.name,
    };

    return Scaffold(
      appBar: AppHeader(
        title: 'Categorías',
        showBack: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: Material(
              color: cs.surface,
              shape: CircleBorder(
                side: BorderSide(color: context.dulce.border),
              ),
              child: IconButton(
                tooltip: 'Favoritos',
                onPressed: () => context.push(AppRoutes.favorites),
                icon: AppSvgAsset(
                  AppAssets.navFavorites,
                  width: 20,
                  height: 20,
                  color: cs.primary,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(categoriesProvider);
          ref.invalidate(branchCatalogProvider);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppSearchField(
                            controller: _searchCtrl,
                            hint: '¿Qué se te antoja hoy?',
                            onChanged: _onSearchChanged,
                            onClear: () => _onSearchChanged(''),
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
                            tooltip: 'Filtros y orden',
                            onPressed: _openFilterSheet,
                            constraints: const BoxConstraints(
                              minWidth: 50,
                              minHeight: 50,
                            ),
                            icon: AppSvgAsset(
                              AppAssets.actionFilter,
                              width: 20,
                              height: 20,
                              color:
                                  hasActiveFilters ? cs.onPrimary : cs.primary,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height:
                        HomeCategoryItem.size + 12 + 18 * scale.clamp(1.0, 2.0),
                    child: categoriesAsync.when(
                      loading: () => ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        itemCount: 5,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (_, __) => const Align(
                          alignment: Alignment.topCenter,
                          child: ShimmerBox(
                            width: HomeCategoryItem.size,
                            height: HomeCategoryItem.size,
                            borderRadius:
                                BorderRadius.all(Radius.circular(999)),
                          ),
                        ),
                      ),
                      error: (_, __) => const SizedBox.shrink(),
                      data: (cats) => ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        scrollDirection: Axis.horizontal,
                        itemCount: cats.length + 1,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (_, idx) {
                          if (idx == 0) {
                            return HomeCategoryItem(
                              label: 'Todos',
                              imageAsset: AppAssets.categoryPhotoAll,
                              selected: _categoryId == null,
                              onTap: () => setState(() {
                                _categoryId = null;
                                _visibleCount = _pageSize;
                              }),
                            );
                          }
                          final cat = cats[idx - 1];
                          return HomeCategoryItem(
                            label: cat.name,
                            imageAsset:
                                AppAssets.categoryPhotoForName(cat.name),
                            selected: _categoryId == cat.id,
                            onTap: () => setState(() {
                              _categoryId = cat.id;
                              _visibleCount = _pageSize;
                            }),
                          );
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.sm,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Catálogo en sucursal',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _openFilterSheet,
                          icon: const Icon(LucideIcons.arrowUpDown, size: 15),
                          label: const Text('Ordenar'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            catalogAsync.when(
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  child: CatalogSkeleton(),
                ),
              ),
              error: (err, _) => SliverToBoxAdapter(
                child: AppErrorView(
                  message: AppErrorView.describe(err),
                  onRetry: () => ref.invalidate(branchCatalogProvider),
                ),
              ),
              data: (items) {
                final filtered = items.where((p) {
                  final matchesCat =
                      _categoryId == null || p.categoryId == _categoryId;
                  final matchesStock = !_onlyInStock || p.stock > 0;
                  final matchesQuery = _query.isEmpty ||
                      p.name.toLowerCase().contains(_query) ||
                      p.sku.toLowerCase().contains(_query);
                  return matchesCat && matchesStock && matchesQuery;
                }).toList();

                switch (_sort) {
                  case _CatalogSort.priceAsc:
                    filtered.sort((a, b) => a.price.compareTo(b.price));
                  case _CatalogSort.priceDesc:
                    filtered.sort((a, b) => b.price.compareTo(a.price));
                  case _CatalogSort.nameAsc:
                    filtered.sort((a, b) => a.name.compareTo(b.name));
                  case _CatalogSort.defaultOrder:
                    break;
                }

                if (filtered.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: AppEmptyState(
                      icon: LucideIcons.searchX,
                      illustrationAsset: AppAssets.chefSearch,
                      title: 'Sin resultados',
                      message:
                          'No encontramos postres que coincidan con tu búsqueda o filtros actuales.',
                    ),
                  );
                }

                final visible = filtered.take(_visibleCount).toList();
                final hasMore = visible.length < filtered.length;

                return SliverMainAxisGroup(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.xs,
                        AppSpacing.lg,
                        AppSpacing.lg,
                      ),
                      sliver: SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: AppSpacing.md,
                          mainAxisSpacing: AppSpacing.md + 2,
                          mainAxisExtent: HomeProductCard.extentFor(
                            (width -
                                    AppSpacing.lg * 2 -
                                    AppSpacing.md * (columns - 1)) /
                                columns,
                            scale,
                          ),
                        ),
                        itemCount: visible.length,
                        itemBuilder: (_, index) {
                          final product = visible[index];
                          return HomeProductCard(
                            key: ValueKey(product.id),
                            name: product.name,
                            price: product.price,
                            imageUrl: product.imageUrl,
                            heroTag: 'catalog-product-${product.id}',
                            category: categoryNames[product.categoryId],
                            soldOut: product.stock == 0,
                            isFavorite: favorites.contains(product.id),
                            onTap: () => context.push(
                              AppRoutes.productDetail(product.id),
                              extra: 'catalog-product-${product.id}',
                            ),
                            onToggleFavorite: () => ref
                                .read(favoritesProvider.notifier)
                                .toggle(product.id),
                            onAddToCart: product.stock > 0
                                ? () async => addWithCartFeedback(
                                      context,
                                      ref,
                                      product,
                                    )
                                : null,
                          );
                        },
                      ),
                    ),
                    if (hasMore)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            0,
                            AppSpacing.lg,
                            AppSpacing.xxl,
                          ),
                          child: AppOutlinedButton(
                            label:
                                'Cargar más (${filtered.length - visible.length} restantes)',
                            onPressed: () =>
                                setState(() => _visibleCount += _pageSize),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            // Espacio para la barra de navegación flotante.
            SliverToBoxAdapter(
              child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
            ),
          ],
        ),
      ),
    );
  }
}
