import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/app/theme/v5_design_system.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/screens/register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Widget _app({ThemeMode mode = ThemeMode.light}) => ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: const RegisterScreen(),
      ),
    );

Finder _field(String hint) => find.widgetWithText(TextFormField, hint);

bool _buttonEnabled(WidgetTester tester) {
  final button = tester.widget<V5PrimaryButton>(
    find.widgetWithText(V5PrimaryButton, 'Crear cuenta'),
  );
  return button.onPressed != null;
}

void main() {
  testWidgets('Sin errores prematuros: el correo se valida al salir del campo',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(_field('Correo electrónico'), 'ana@');
    await tester.pump();
    expect(find.text('Ingresa un correo electrónico válido.'), findsNothing);

    // Al pasar al siguiente campo aparece el mensaje breve y se conserva el
    // texto introducido.
    await tester.tap(_field('Nombre'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa un correo electrónico válido.'), findsOneWidget);
    expect(find.text('ana@'), findsOneWidget);

    await tester.enterText(_field('Correo electrónico'), 'ana@example.com');
    await tester.pumpAndSettle();
    expect(find.text('Ingresa un correo electrónico válido.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('Confirmación en tiempo real y botón condicionado ($mode)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1200);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(mode: mode));
      await tester.pumpAndSettle();

      expect(_buttonEnabled(tester), isFalse);
      // Términos desmarcados al inicio y consultables desde el texto.
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      expect(
        find.textContaining('términos y condiciones', findRichText: true),
        findsOneWidget,
      );

      await tester.enterText(_field('Nombre'), 'Ana');
      await tester.enterText(_field('Apellido'), 'Paz');
      await tester.enterText(_field('Correo electrónico'), 'ana@example.com');
      await tester.enterText(
        _field('Contraseña (mín. 8 caracteres)'),
        'gatoazul',
      );
      await tester.pumpAndSettle();
      // El medidor aparece al escribir la contraseña.
      expect(find.text('Seguridad de contraseña'), findsOneWidget);

      // Escritura parcial: aún sin error.
      await tester.enterText(_field('Confirmar contraseña'), 'gato');
      await tester.pumpAndSettle();
      expect(find.text('Las contraseñas no coinciden.'), findsNothing);

      // Misma longitud y distinta: borde rojo y mensaje breve.
      await tester.enterText(_field('Confirmar contraseña'), 'gatoazux');
      await tester.pumpAndSettle();
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleCheck), findsNothing);

      // Coincide: check verde.
      await tester.enterText(_field('Confirmar contraseña'), 'gatoazul');
      await tester.pumpAndSettle();
      expect(find.text('Las contraseñas no coinciden.'), findsNothing);
      expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);

      // Campos válidos pero sin aceptar términos: sigue deshabilitado.
      expect(_buttonEnabled(tester), isFalse);
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(_buttonEnabled(tester), isTrue);

      // Un campo inválido vuelve a deshabilitarlo.
      await tester.enterText(_field('Correo electrónico'), 'ana@');
      await tester.pumpAndSettle();
      expect(_buttonEnabled(tester), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Cada contraseña alterna su visibilidad de forma independiente',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    final toggles = find.byTooltip('Mostrar contraseña');
    expect(toggles, findsNWidgets(2));
    await tester.tap(toggles.first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
    expect(find.byTooltip('Mostrar contraseña'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
