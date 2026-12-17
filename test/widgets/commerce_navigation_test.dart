import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/shared/widgets/navigation/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const surfaces = [
    Size(320, 568),
    Size(360, 640),
    Size(360, 800),
    Size(375, 812),
    Size(390, 844),
    Size(412, 915),
    Size(430, 932),
    Size(600, 960),
    Size(768, 1024),
    Size(1024, 1366),
    Size(812, 375),
  ];

  for (final surface in surfaces) {
    testWidgets('Carrito es accesible en $surface con texto al 200 %',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = surface;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final useRail = surface.width >= AppRailNavigation.minWidth &&
          surface.height >= AppRailNavigation.minHeight;
      var tappedIndex = -1;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: useRail
                ? AppRailNavigation(
                    currentIndex: 2,
                    onTap: (index) => tappedIndex = index,
                    cartCount: 12,
                  )
                : null,
            bottomNavigationBar: useRail
                ? null
                : AppBottomNavigation(
                    currentIndex: 2,
                    onTap: (index) => tappedIndex = index,
                    cartCount: 12,
                  ),
          ),
        ),
      );
      for (final label in [
        'Inicio',
        'Productos',
        'Carrito',
        'Pedidos',
        'Perfil',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      final cartTab = find.text('Carrito');
      expect(cartTab, findsOneWidget);
      await tester.tap(cartTab);
      expect(tappedIndex, 2);
      expect(tester.takeException(), isNull);
    });
  }
}
