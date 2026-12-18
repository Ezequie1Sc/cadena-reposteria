import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/branches/presentation/providers/branches_provider.dart';
import 'package:dulcegestion_mobile/features/catalog/domain/entities/catalog_models.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/features/home/presentation/screens/home_screen.dart';
import 'package:dulcegestion_mobile/features/onboarding/presentation/screens/welcome_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sizes = [Size(320, 568), Size(812, 375), Size(1024, 1366)];

  for (final size in sizes) {
    testWidgets('La bienvenida conserva sus acciones en $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(const WelcomeScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continuar como invitado'));
      expect(
        find.text('Continuar como invitado').hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Inicio presenta el carrusel y catálogo disponible en $size',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.padding = const FakeViewPadding(top: 32);
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeBranchProvider.overrideWithValue(null),
            categoriesProvider.overrideWith((_) async => []),
            branchCatalogProvider.overrideWith(
              (_) async => [
                const BranchProduct(
                  id: 1,
                  sku: 'TEST-1',
                  name: 'Pastel de prueba',
                  price: Money.fromCentavos(36000),
                  stock: 2,
                ),
              ],
            ),
          ],
          child: _app(const HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      for (final tooltip in ['Favoritos', 'Notificaciones']) {
        final action = find.byTooltip(tooltip);
        expect(action.hitTestable(), findsOneWidget);
        expect(tester.getTopLeft(action).dy, greaterThanOrEqualTo(32));
      }
      expect(find.byTooltip('Filtrar productos'), findsOneWidget);
      expect(find.text('Explorar catálogo'), findsNothing);
      expect(find.text('Repostería artesanal'), findsNothing);
      final explore = find.byTooltip('Explorar catálogo');
      await tester.ensureVisible(explore);
      await tester.pumpAndSettle();
      expect(explore.hitTestable(), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pastel de prueba'),
        250,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .first,
      );
      expect(find.text('Pastel de prueba'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

Widget _app(Widget home) {
  return MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(2),
        disableAnimations: true,
      ),
      child: child!,
    ),
    home: home,
  );
}
