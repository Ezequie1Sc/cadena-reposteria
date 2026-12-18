import 'package:dulcegestion_mobile/app/theme/app_colors.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/shared/widgets/buttons/app_buttons.dart';
import 'package:dulcegestion_mobile/shared/widgets/commerce/app_commerce_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppTheme usa paleta oficial Borgoña & Crema en claro y Borgoña Nocturno en oscuro', () {
    expect(AppTheme.light.colorScheme.primary, AppColors.burgundy);
    expect(AppTheme.light.colorScheme.secondary, AppColors.cherry);
    expect(AppTheme.light.colorScheme.tertiary, AppColors.caramel);
    expect(AppTheme.light.scaffoldBackgroundColor, AppColors.lightBackground);
    expect(AppTheme.dark.scaffoldBackgroundColor, AppColors.darkBackground);
    expect(AppTheme.dark.colorScheme.primary, AppColors.darkAccent);
  });

  testWidgets('AppPrimaryButton bloquea doble pulsación en estado de carga',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: AppPrimaryButton(
            label: 'Confirmar',
            isLoading: true,
            onPressed: () => taps++,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(FilledButton));
    expect(taps, 0);
  });

  testWidgets('OrderStatusBadge y PaymentStatusBadge muestran etiquetas claras',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Column(
            children: [
              OrderStatusBadge(status: 'EN_CAMINO'),
              PaymentStatusBadge(status: 'PENDIENTE'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('En camino'), findsOneWidget);
    expect(find.text('Pago pendiente'), findsOneWidget);
  });
}
