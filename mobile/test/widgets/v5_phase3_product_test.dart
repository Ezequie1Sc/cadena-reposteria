import 'dart:async';

import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/catalog/domain/entities/catalog_models.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:dulcegestion_mobile/features/product_details/domain/product_recommendations.dart';
import 'package:dulcegestion_mobile/features/product_details/presentation/screens/product_detail_screen.dart';
import 'package:dulcegestion_mobile/shared/widgets/commerce/sold_out_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyFavorites extends FavoritesNotifier {
  @override
  Set<int> build() => <int>{};
}

BranchProduct _p(int id, String name, int cat, {int stock = 5}) =>
    BranchProduct(
      id: id,
      name: name,
      sku: 'SKU-$id',
      price: const Money.fromCentavos(3500),
      stock: stock,
      categoryId: cat,
    );

const _categories = [
  CategoryItem(id: 1, name: 'Galletas'),
  CategoryItem(id: 2, name: 'Bebidas'),
  CategoryItem(id: 3, name: 'Pasteles'),
  CategoryItem(id: 4, name: 'Croissants'),
  CategoryItem(id: 5, name: 'Pasteles de temporada', active: false),
];

void main() {
  group('recommendProducts', () {
    final cookie = _p(1, 'Galleta chispas', 1);
    final catalog = [
      cookie,
      _p(2, 'Malteada', 2),
      _p(3, 'Café frío', 2),
      _p(4, 'Cheesecake', 3),
      _p(5, 'Pastel agotado', 3, stock: 0),
      _p(6, 'Croissant', 4),
      _p(7, 'Pastel inactivo', 5),
      _p(2, 'Malteada', 2),
    ];

    test('galletas → bebidas y pasteles; excluye actual, agotados, '
        'inactivos y duplicados', () {
      final result = recommendProducts(
        product: cookie,
        catalog: catalog,
        categories: _categories,
      );
      expect(result.map((p) => p.id), [2, 4, 3]);
    });

    test('sin relación o sin categoría conocida no recomienda', () {
      expect(
        recommendProducts(
          product: _p(9, 'Sin categoría', 99),
          catalog: catalog,
          categories: _categories,
        ),
        isEmpty,
      );
    });
  });

  Future<void> pumpDetail(
    WidgetTester tester, {
    required FutureOr<List<BranchProduct>> Function(Ref) catalog,
    required BranchProduct product,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productDetailProvider(product.id)
              .overrideWith((ref) async => product),
          categoriesProvider.overrideWith((ref) async => _categories),
          branchCatalogProvider.overrideWith(catalog),
          favoritesProvider.overrideWith(_EmptyFavorites.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ProductDetailScreen(productId: product.id),
        ),
      ),
    );
  }

  testWidgets('detalle agotado: sello, compra deshabilitada y '
      'recomendaciones disponibles', (tester) async {
    final soldOut = _p(1, 'Galleta chispas', 1, stock: 0);
    await pumpDetail(
      tester,
      product: soldOut,
      catalog: (_) async => [soldOut, _p(2, 'Malteada', 2)],
    );
    await tester.pumpAndSettle();

    final overlay =
        tester.widget<SoldOutOverlay>(find.byType(SoldOutOverlay));
    expect(overlay.visible, isTrue);
    expect(find.text('AGOTADO'), findsOneWidget);
    expect(find.text('Producto agotado'), findsOneWidget);
    expect(find.byTooltip('Aumentar cantidad'), findsOneWidget);
    expect(find.text('Combina tu antojo'), findsOneWidget);
    expect(find.text('Malteada'), findsOneWidget);
    expect(find.byTooltip('Ampliar fotografía'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mientras el catálogo carga no se marca como agotado',
      (tester) async {
    final product = _p(1, 'Galleta chispas', 1);
    final pending = Completer<List<BranchProduct>>();
    await pumpDetail(
      tester,
      product: product,
      catalog: (_) => pending.future,
    );
    await tester.pump();
    await tester.pump();

    final overlay =
        tester.widget<SoldOutOverlay>(find.byType(SoldOutOverlay));
    expect(overlay.visible, isFalse);
    expect(find.text('Producto agotado'), findsNothing);
    expect(find.text('Agregar al carrito'), findsOneWidget);
    expect(find.text('Combina tu antojo'), findsNothing);
    pending.complete([product]);
    await tester.pumpAndSettle();
  });

  testWidgets('con existencias muestra total dinámico', (tester) async {
    final product = _p(1, 'Galleta chispas', 1);
    await pumpDetail(
      tester,
      product: product,
      catalog: (_) async => [product],
    );
    await tester.pumpAndSettle();
    // Precio unitario y total del botón comparten importe inicial.
    expect(find.text(r'$35.00 MXN'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Aumentar cantidad'));
    await tester.pumpAndSettle();
    expect(find.text(r'$70.00 MXN'), findsOneWidget);
    expect(find.text('Combina tu antojo'), findsNothing);
  });
}
