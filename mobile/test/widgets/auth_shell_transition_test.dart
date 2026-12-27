import 'package:dulcegestion_mobile/app/router/app_routes.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/constants/app_assets.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/screens/register_screen.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/widgets/auth_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Replica la configuración de rutas: Login y Register comparten la página.
Widget _app({ThemeMode mode = ThemeMode.light, bool reduceMotion = false}) {
  Page<void> page(Widget child) => NoTransitionPage<void>(
        key: const ValueKey('auth-shell-page'),
        child: child,
      );
  final router = GoRouter(
    initialLocation: AppRoutes.login,
    routes: [
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (_, __) => page(const LoginScreen()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (_, __) => page(const RegisterScreen()),
      ),
    ],
  );
  return ProviderScope(
    child: MaterialApp.router(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
    ),
  );
}

void _setSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

double _mascotHeight(WidgetTester tester) => tester
    .getSize(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == AppAssets.chefAuth,
      ),
    )
    .height;

void main() {
  testWidgets('Login y Register se transforman en el mismo lienzo y regresan',
      (tester) async {
    _setSize(tester, const Size(390, 844));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    final shellState = tester.state(find.byType(AuthShell));
    final loginMascot = _mascotHeight(tester);
    expect(find.text('Iniciar sesión con'), findsOneWidget);

    await tester.tap(find.textContaining('Regístrate', findRichText: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // A mitad de la transición conviven ambos formularios y la mascota está
    // interpolando su escala; el lienzo es el mismo estado (sin recrearse).
    expect(find.text('Crear cuenta'), findsWidgets);
    expect(find.text('Iniciar sesión con'), findsOneWidget);
    final midMascot = _mascotHeight(tester);
    expect(midMascot, lessThan(loginMascot));
    expect(tester.state(find.byType(AuthShell)), same(shellState));

    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión con'), findsNothing);
    expect(find.text('Confirmar contraseña'), findsOneWidget);
    final registerMascot = _mascotHeight(tester);
    expect(registerMascot, lessThan(midMascot));

    await tester.ensureVisible(
      find.textContaining('Inicia sesión', findRichText: true),
    );
    await tester.tap(find.textContaining('Inicia sesión', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión con'), findsOneWidget);
    expect(find.text('Confirmar contraseña'), findsNothing);
    expect(_mascotHeight(tester), moreOrLessEquals(loginMascot));
    expect(tester.state(find.byType(AuthShell)), same(shellState));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Con reducción de movimiento el cambio es inmediato',
      (tester) async {
    _setSize(tester, const Size(390, 844));
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Regístrate', findRichText: true));
    await tester.pump();
    await tester.pump();
    expect(find.text('Iniciar sesión con'), findsNothing);
    expect(find.text('Confirmar contraseña'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(812, 375)]) {
    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Login y Register sin overflow en $size ($mode)',
          (tester) async {
        _setSize(tester, size);
        await tester.pumpWidget(_app(mode: mode));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(
          find.textContaining('Regístrate', findRichText: true),
        );
        await tester.tap(find.textContaining('Regístrate', findRichText: true));
        await tester.pumpAndSettle();
        expect(find.text('Crear cuenta'), findsWidgets);
        await tester.ensureVisible(
          find.textContaining('Inicia sesión', findRichText: true),
        );
        expect(
          find
              .textContaining('Inicia sesión', findRichText: true)
              .hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
