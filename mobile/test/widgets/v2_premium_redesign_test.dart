import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:dulcegestion_mobile/features/cart/presentation/screens/cart_screen.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/providers/catalog_provider.dart';
import 'package:dulcegestion_mobile/features/catalog/presentation/screens/catalog_screen.dart';
import 'package:dulcegestion_mobile/features/favorites/presentation/screens/favorites_screen.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/payment_visual.dart';
import 'package:dulcegestion_mobile/shared/widgets/cards/app_cards.dart';
import 'package:dulcegestion_mobile/shared/widgets/feedback/app_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child, {bool dark = false}) {
    return ProviderScope(
      overrides: [
        categoriesProvider.overrideWith((_) async => []),
        branchCatalogProvider.overrideWith((_) async => []),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: w!,
        ),
        home: child,
      ),
    );
  }

  testWidgets('OrderCard maneja folios UUID extensos sin overflow en 320dp',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: OrderCard(
              folio: 'DG-2026-550e8400-e29b-41d4-a716-446655440000',
              dateLabel: '07 dic 2026',
              status: 'PREPARANDO',
              paymentStatus: 'APROBADO',
              modality: 'DOMICILIO',
              total: const Money.fromCentavos(42500),
              itemCount: 3,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Copiar folio completo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LoginScreen V5.0 retira Explorar como invitado de la interfaz',
      (tester) async {
    await tester.pumpWidget(wrap(const LoginScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Explorar como invitado'), findsNothing);
    expect(find.text('Iniciar sesión con'), findsOneWidget);
    expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'LoginScreen muestra botón Continuar con Google sin simular sesión',
      (tester) async {
    await tester.pumpWidget(wrap(const LoginScreen()));
    await tester.pumpAndSettle();
    // Botón compacto: el texto se expone como tooltip y etiqueta accesible.
    expect(find.byTooltip('Continuar con Google'), findsOneWidget);
    expect(find.bySemanticsLabel('Continuar con Google'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Continuar con Google'));
    await tester.tap(find.byTooltip('Continuar con Google'));
    await tester.pumpAndSettle();
    expect(find.text('Acceso con Google'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(LoginScreen)),
    );
    expect(container.read(authProvider).isAuthenticated, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Carrito vacío, Favoritos vacío y Catálogo sin resultados rinden en tema oscuro',
      (tester) async {
    for (final screen in const [
      CartScreen(),
      FavoritesScreen(),
      CatalogScreen(),
    ]) {
      await tester.pumpWidget(wrap(screen, dark: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Estados de pago y error de conexión se muestran sin excepciones',
      (tester) async {
    for (final state in [
      FinancialState.checking,
      FinancialState.approved,
      FinancialState.rejected,
    ]) {
      await tester.pumpWidget(
        wrap(
          PaymentVisual(
            state: state,
            title: 'Estado ${state.name}',
            message: 'Verificación desde el servidor.',
            actions: [
              OutlinedButton(onPressed: () {}, child: const Text('Continuar')),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Estado ${state.name}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: AppOfflineView(onRetry: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión a internet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
