import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../../branches/presentation/providers/branches_provider.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../domain/entities/catalog_models.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(ref.watch(dioClientProvider).instance);
});

final categoriesProvider = FutureProvider<List<CategoryItem>>((ref) async {
  return ref.watch(catalogRepositoryProvider).getCategories();
});

/// Combina stock real de la sucursal activa con metadatos de categoría/descripción.
final branchCatalogProvider = FutureProvider<List<BranchProduct>>((ref) async {
  final branch = ref.watch(activeBranchProvider);
  if (branch == null) return const [];
  final repo = ref.watch(catalogRepositoryProvider);
  final cancelToken = CancelToken();
  ref.onDispose(cancelToken.cancel);
  const pageSize = 100;
  final branchItems = <BranchProduct>[];
  final ids = <int>{};
  for (var offset = 0; !cancelToken.isCancelled; offset += pageSize) {
    final page = await repo.getBranchCatalog(
      branchId: branch.id,
      limit: pageSize,
      offset: offset,
      cancelToken: cancelToken,
    );
    final previous = ids.length;
    branchItems.addAll(page.where((p) => ids.add(p.id)));
    if (page.length < pageSize || ids.length == previous) break;
  }
  if (branchItems.isEmpty) return const [];
  try {
    final byId = <int, BranchProduct>{};
    final seen = <int>{};
    for (var offset = 0;
        !cancelToken.isCancelled && byId.length < ids.length;
        offset += pageSize) {
      final page = await repo.searchGlobalProducts(
        limit: pageSize,
        offset: offset,
        cancelToken: cancelToken,
      );
      final previous = seen.length;
      for (final product in page) {
        seen.add(product.id);
        if (ids.contains(product.id)) byId[product.id] = product;
      }
      if (page.length < pageSize || seen.length == previous) break;
    }
    return branchItems.map((item) {
      final meta = byId[item.id];
      if (meta == null) return item;
      return item.copyWith(
        categoryId: meta.categoryId,
        description: meta.description,
      );
    }).toList();
  } catch (_) {
    return branchItems;
  }
});

final productDetailProvider =
    FutureProvider.family<BranchProduct, int>((ref, id) async {
  final catalog = ref.watch(branchCatalogProvider).valueOrNull ?? const [];
  final match = catalog.where((p) => p.id == id).firstOrNull;
  return ref.watch(catalogRepositoryProvider).getProductDetail(
        id,
        knownStock: match?.stock ?? 0,
      );
});
