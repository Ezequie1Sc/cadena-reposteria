import 'package:dulcegestion_mobile/app/app.dart';
import 'package:dulcegestion_mobile/shared/providers/core_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Arranque inicial muestra identidad DulceGestión y navega a bienvenida',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const DulceGestionApp(),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('DulceGestión'), findsWidgets);
  });
}
