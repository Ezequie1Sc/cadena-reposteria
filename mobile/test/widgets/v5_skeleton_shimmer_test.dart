// V5.0 — Sistema global de Skeleton Shimmer y estados de pedidos.
import 'dart:async';

import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/features/catalog/domain/entities/catalog_models.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:dulcegestion_mobile/features/favorites/presentation/screens/favorites_screen.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/widgets/orders_ui.dart';
import 'package:dulcegestion_mobile/shared/widgets/loading/app_skeletons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class _Favorites extends FavoritesNotifier {
  @override
  Set<int> build() => {7};
}

Widget _app(Widget child, {bool reduceMotion = false, double textScale = 1}) =>
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: V5ShimmerScope(child: inner!),
      ),
      home: Scaffold(body: child),
    );

void main() {
  group('Sistema centralizado', () {
    test('colores y ciclo del shimmer', () {
      expect(V5Skeleton.base, const Color(0xFFD6CEC6));
      expect(V5Skeleton.mid, const Color(0xFFE3DBD3));
      expect(V5Skeleton.highlight, const Color(0xFFFFFDF9));
      expect(V5Skeleton.cycle, const Duration(milliseconds: 1250));
    });

    testWidgets(
        'un solo reloj compartido que corre con skeletons y se detiene sin ellos',
        (tester) async {
      final show = ValueNotifier(true);
      addTearDown(show.dispose);
      await tester.pumpWidget(
        _app(
          ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (_, visible, __) => visible
                ? const Column(
                    children: [
                      ShimmerBox(width: 120, height: 20),
                      ShimmerBox(width: 80, height: 40),
                    ],
                  )
                : const Text('Contenido real'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.hasRunningAnimations, isTrue);
      // Mantiene exactamente las dimensiones pedidas.
      expect(
        tester.getSize(find.byType(ShimmerBox).first),
        const Size(120, 20),
      );
      show.value = false;
      await tester.pump();
      await tester.pump();
      // Sin skeletons visibles el reloj se detiene: nunca hay carga infinita
      // escondida ni trabajo de animación innecesario.
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('Contenido real'), findsOneWidget);
    });

    testWidgets('movimiento reducido: bloque estático sin animación',
        (tester) async {
      await tester.pumpWidget(
        _app(
          const ShimmerBox(width: 100, height: 20),
          reduceMotion: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(ShimmerBox), findsOneWidget);
    });

    testWidgets('sin scope (aislado) libera su reloj propio al desmontarse',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ShimmerBox(width: 40, height: 40)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('Skeletons específicos', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('se dibujan sin overflow ni spinners a 320 dp (x$scale)',
          (tester) async {
        tester.view
          ..physicalSize = const Size(320, 900)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final skeleton in <Widget>[
          const SingleChildScrollView(
            child: ProductGridSkeleton(columns: 2),
          ),
          const ProductDetailSkeleton(),
          const AddressListSkeleton(),
          const BranchListSkeleton(),
          const SingleChildScrollView(child: SpeiInstructionsSkeleton()),
          const SessionListSkeleton(),
          const Center(child: CategoryItemSkeleton()),
          const OrdersSkeletonList(),
        ]) {
          await tester.pumpWidget(_app(skeleton, textScale: scale));
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(find.byType(ShimmerBox), findsWidgets);
        }
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('la rejilla replica el alto de celda de las tarjetas reales',
        (tester) async {
      tester.view
        ..physicalSize = const Size(360, 1200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          const Padding(
            padding: EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: ProductGridSkeleton(columns: 2, crossSpacing: 16),
            ),
          ),
        ),
      );
      const cell = (320 - 16) / 2;
      final card = tester.getSize(find.byType(ProductCardSkeleton).first);
      expect(card.width, closeTo(cell, 0.01));
      expect(card.height, closeTo(cell / (4 / 5) + 92, 0.01));
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Pantallas', () {
    testWidgets(
        'Favoritos con catálogo cargando muestra skeleton y nunca el estado vacío',
        (tester) async {
      final catalog = Completer<List<BranchProduct>>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            favoritesProvider.overrideWith(_Favorites.new),
            branchCatalogProvider.overrideWith((_) => catalog.future),
            categoriesProvider.overrideWith((_) async => const []),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (_, child) => V5ShimmerScope(child: child!),
            home: const FavoritesScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byKey(const ValueKey('product-grid-skeleton')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      catalog.complete(const []);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Estado de pedido', () {
    testWidgets(
        'Confirmado: círculo verde sólido con check blanco, sin cápsula ni punto',
        (tester) async {
      await tester.pumpWidget(
        _app(const Center(child: OrderStatusMark(status: 'CONFIRMADO'))),
      );
      expect(find.text('Confirmado'), findsOneWidget);
      expect(find.byType(StatusDot), findsNothing);
      final glyph = tester.widget<StatusGlyph>(
        find.byKey(const ValueKey('order-status-mark')),
      );
      expect(glyph.color, const Color(0xFF37845A));
      expect(glyph.icon, LucideIcons.check);
      expect(glyph.size, inInclusiveRange(18, 20));
      final circle = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('order-status-mark')),
          matching: find.byType(Container),
        ),
      );
      final deco = circle.decoration! as BoxDecoration;
      expect(deco.shape, BoxShape.circle);
      expect(deco.border, isNull);
      expect(deco.boxShadow, isNull);
      final icon = tester.widget<Icon>(find.byIcon(LucideIcons.check));
      expect(icon.color, Colors.white);
      final label = tester.widget<Text>(find.text('Confirmado'));
      expect(label.style!.fontWeight, FontWeight.w600);
      expect(label.style!.color, const Color(0xFF37845A));
      expect(
        tester.getTopLeft(find.text('Confirmado')).dx -
            tester.getTopRight(find.byType(StatusGlyph)).dx,
        6,
      );
    });

    testWidgets('cada estado real usa su icono y color semántico',
        (tester) async {
      const cases = {
        'RECIBIDO': ('Recibido', LucideIcons.clock),
        'PREPARANDO': ('En preparación', LucideIcons.chefHat),
        'LISTO_PARA_RECOGER': ('Listo para recoger', LucideIcons.shoppingBag),
        'EN_CAMINO': ('En camino', LucideIcons.truck),
        'ENTREGADO': ('Entregado', LucideIcons.check),
        'CANCELADO': ('Cancelado', LucideIcons.x),
      };
      for (final entry in cases.entries) {
        await tester.pumpWidget(
          _app(Center(child: OrderStatusMark(status: entry.key))),
        );
        expect(find.text(entry.value.$1), findsOneWidget, reason: entry.key);
        expect(find.byIcon(entry.value.$2), findsOneWidget, reason: entry.key);
        final glyph = tester.widget<StatusGlyph>(find.byType(StatusGlyph));
        expect(glyph.color, orderStatusVisual(entry.key).color);
      }
    });
  });
}
