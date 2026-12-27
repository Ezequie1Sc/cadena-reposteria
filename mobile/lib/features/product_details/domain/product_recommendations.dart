import '../../../core/constants/app_assets.dart';
import '../../catalog/domain/entities/catalog_models.dart';

/// Familias de categorías, derivadas del nombre real de cada categoría con el
/// mismo clasificador que usan los iconos y fotografías.
enum ProductFamily {
  cookies,
  croissants,
  cakes,
  cupcakes,
  flan,
  donuts,
  drinks,
  chocolates,
  desserts,
  other,
}

ProductFamily productFamilyForCategory(String categoryName) {
  final icon = AppAssets.categoryIconForName(categoryName);
  return switch (icon) {
    AppAssets.categoryCookies => ProductFamily.cookies,
    AppAssets.categoryCroissants => ProductFamily.croissants,
    AppAssets.categoryCakes => ProductFamily.cakes,
    AppAssets.categoryCupcakes => ProductFamily.cupcakes,
    AppAssets.categoryFlan => ProductFamily.flan,
    AppAssets.categoryDonuts => ProductFamily.donuts,
    AppAssets.categoryDrinks => ProductFamily.drinks,
    AppAssets.categoryChocolates => ProductFamily.chocolates,
    AppAssets.categoryDesserts => ProductFamily.desserts,
    _ => ProductFamily.other,
  };
}

/// Relaciones complementarias, en orden de prioridad.
const Map<ProductFamily, List<ProductFamily>> _complements = {
  ProductFamily.cookies: [ProductFamily.drinks, ProductFamily.cakes],
  ProductFamily.croissants: [ProductFamily.drinks, ProductFamily.chocolates],
  ProductFamily.cakes: [
    ProductFamily.cupcakes,
    ProductFamily.drinks,
    ProductFamily.chocolates,
  ],
  ProductFamily.cupcakes: [ProductFamily.cookies, ProductFamily.drinks],
  ProductFamily.flan: [ProductFamily.drinks, ProductFamily.desserts],
  ProductFamily.donuts: [ProductFamily.drinks],
  ProductFamily.drinks: [
    ProductFamily.cookies,
    ProductFamily.croissants,
    ProductFamily.cupcakes,
  ],
};

/// Recomendaciones para [product] a partir del catálogo real de la sucursal
/// activa: excluye el producto actual, duplicados, agotados y productos de
/// categorías inactivas. Devuelve como máximo [limit] elementos.
List<BranchProduct> recommendProducts({
  required BranchProduct product,
  required List<BranchProduct> catalog,
  required List<CategoryItem> categories,
  int limit = 6,
}) {
  final byId = {for (final c in categories) c.id: c};
  final current = byId[product.categoryId];
  if (current == null) return const [];
  final targets = _complements[productFamilyForCategory(current.name)];
  if (targets == null) return const [];

  final buckets = {for (final f in targets) f: <BranchProduct>[]};
  final seen = <int>{product.id};
  for (final item in catalog) {
    final category = byId[item.categoryId];
    if (category == null || !category.active || item.stock <= 0) continue;
    final family = productFamilyForCategory(category.name);
    final bucket = buckets[family];
    if (bucket == null || !seen.add(item.id)) continue;
    bucket.add(item);
  }

  // Intercala familias para variar la propuesta (p. ej. bebida, pastel…).
  final result = <BranchProduct>[];
  var index = 0;
  while (result.length < limit) {
    var added = false;
    for (final family in targets) {
      final bucket = buckets[family]!;
      if (index < bucket.length && result.length < limit) {
        result.add(bucket[index]);
        added = true;
      }
    }
    if (!added) break;
    index++;
  }
  return result;
}
