import 'package:intl/date_symbol_data_local.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/catalog/domain/entities/catalog_models.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:dulcegestion_mobile/features/product_details/presentation/screens/product_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyFavorites extends FavoritesNotifier {
  @override
  Set<int> build() => <int>{};
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
  });

  group('Rediseño de Detalle de Producto y Seguimiento de Pedido V3.1.0', () {
    testWidgets(
        'ProductDetailScreen prioriza categoría, nombre, precio y mueve SKU a secundario',
        (tester) async {
      const product = BranchProduct(
        id: 12,
        name: 'Flan napolitano',
        sku: 'PROD-00012',
        price: Money.fromCentavos(34600),
        stock: 8,
        categoryId: 3,
        description: 'Flan artesanal con caramelo suave.',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productDetailProvider(12).overrideWith((ref) async => product),
            categoriesProvider.overrideWith(
              (ref) async => const [CategoryItem(id: 3, name: 'Postres fríos')],
            ),
            favoritesProvider.overrideWith(_EmptyFavorites.new),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ProductDetailScreen(productId: 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Postres fríos'), findsOneWidget);
      expect(find.text('Flan napolitano'), findsOneWidget);
      expect(find.textContaining('346.00 MXN'), findsOneWidget);
      // V5: sin SKU, encabezado tradicional ni etiquetas de inventario.
      expect(find.textContaining('PROD-00012'), findsNothing);
      expect(find.text('Detalle del producto'), findsNothing);
      expect(find.byTooltip('Regresar'), findsOneWidget);
      expect(find.text('Agregar al carrito'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'OrderDetailScreen abrevia folio largo sin desbordamiento a 320 dp y muestra modal completo',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final order = OrderTracking.fromJson({
        'pedido_id': 99,
        'folio': 'PED-D3343037D8A24B24BD0F82BB0724',
        'estado': 'CANCELADO',
        'estado_pago': 'CANCELADO',
        'modalidad': 'RECOGIDA',
        'metodo': 'MERCADO_PAGO',
        'sucursal_id': 1,
        'subtotal': '548.00',
        'descuento': '0.00',
        'envio': '0.00',
        'total': '548.00',
        'productos': [
          {
            'producto_id': 1,
            'nombre': 'Bebida fresas con crema',
            'cantidad': 1,
            'precio_unitario': '49.00',
            'importe': '49.00',
          },
          {
            'producto_id': 2,
            'nombre': 'Pastel de fresa artesanal grande',
            'cantidad': 1,
            'precio_unitario': '499.00',
            'importe': '499.00',
          },
        ],
        'historial': [
          {'estado': 'RECIBIDO', 'created_at': '2026-12-08T19:50:00Z'},
          {'estado': 'CANCELADO', 'created_at': '2026-12-08T19:57:00Z'},
        ],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            orderTrackingProvider(99).overrideWith((ref) async => order),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const OrderDetailScreen(orderId: 99),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PED-D334…0724'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Ver folio completo'));
      await tester.pumpAndSettle();
      expect(find.text('PED-D3343037D8A24B24BD0F82BB0724'), findsOneWidget);
    });
  });
}
