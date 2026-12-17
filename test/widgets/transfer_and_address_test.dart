import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/addresses/presentation/screens/delivery_map.dart';
import 'package:dulcegestion_mobile/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:dulcegestion_mobile/features/payments/presentation/screens/spei_payment_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Buscar un domicilio manual no solicita permisos de GPS',
      (tester) async {
    const channel = MethodChannel('dulcegestion/delivery_location');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return [
        {'label': 'Domicilio de prueba', 'lat': 19.0, 'lon': -90.0},
        {'label': 'Punto inválido', 'lat': 93, 'lon': 300},
      ];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final matches = await searchDeliveryAddress('Domicilio de prueba');
    expect(matches.single.label, 'Domicilio de prueba');
    expect(matches.single.point.longitude, -90);
    expect(calls, ['search']);
  });
  for (final configured in [true, false]) {
    testWidgets(
        'SPEI usa instrucciones configuradas y total autenticado ($configured)',
        (tester) async {
      final instructions = configured
          ? const TransferInstructions(
              'Banco de prueba',
              'Beneficiario de prueba',
              '000000000000000013',
              'Pedido {pedido}',
            )
          : const TransferInstructions('', '', '', '');
      expect(instructions.valid, configured);
      final order = OrderTracking.fromJson({
        'pedido_id': 8,
        'sucursal_id': 1,
        'metodo': 'SPEI',
        'estado': 'RECIBIDO',
        'estado_pago': 'SIN_PAGO',
        'total': '123.45',
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            transferInstructionsProvider.overrideWithValue(instructions),
            orderTrackingProvider(8).overrideWith((_) async => order),
          ],
          child: const MaterialApp(
            home: SpeiPaymentScreen(orderId: 8, amount: Money.zero),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (configured) {
        expect(find.text('Pedido 8'), findsOneWidget);
        expect(find.byTooltip('Copiar CLABE'), findsOneWidget);
        expect(find.text('123.45'), findsOneWidget);
        expect(find.text('Pendiente de verificación'), findsOneWidget);
      } else {
        expect(find.text('Registrar transferencia'), findsNothing);
        expect(find.textContaining('aún no están disponibles'), findsOneWidget);
      }
    });
  }
}
