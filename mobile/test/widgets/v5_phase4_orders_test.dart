import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/core/utils/money.dart';
import 'package:dulcegestion_mobile/features/orders/data/export/ticket_image_exporter.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/domain/sat_catalogs.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/screens/ticket_screen.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/widgets/order_tracking_widgets.dart';
import 'package:dulcegestion_mobile/shared/widgets/commerce/app_commerce_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Map<String, dynamic> _ticketJson({bool paid = true}) => {
      'id': 5,
      'numero_ticket': 'MOV-00000025',
      'fecha_emision': '2026-12-22T22:57:00Z',
      'sucursal_nombre': 'Sucursal Calkiní QA',
      'pagado': paid,
      'aviso': 'Documento de demostración sin valor comercial ni fiscal.',
      'venta': {
        'total': '1280.00',
        'detalles': [
          {'cantidad': 1},
          {'cantidad': 3},
        ],
      },
      'metodos': {'2': 'Mercado Pago'},
      'pagos': [
        {'metodo_pago_id': 2, 'estado': paid ? 'APROBADO' : 'PENDIENTE'},
      ],
    };

OrderTracking _order(
  String status,
  List<String> history, {
  String modality = 'RECOGIDA',
}) =>
    OrderTracking.fromJson({
      'pedido_id': 1,
      'folio': 'PED-1',
      'estado': status,
      'estado_pago': 'APROBADO',
      'modalidad': modality,
      'metodo': 'MERCADO_PAGO',
      'sucursal_id': 1,
      'subtotal': '10.00',
      'descuento': '0.00',
      'envio': '0.00',
      'total': '10.00',
      'productos': const <Map<String, dynamic>>[],
      'historial': [
        for (var i = 0; i < history.length; i++)
          {
            'estado': history[i],
            'created_at': '2026-12-22T1$i:00:00Z',
          },
      ],
    });

void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  test('ticket usa método de pago y unidades reales del backend', () {
    final ticket = TicketRecord.fromJson(_ticketJson());
    expect(ticket.paymentMethodName, 'Mercado Pago');
    expect(ticket.productCount, 4);
    expect(ticket.total, Money.parse('1280.00'));
    expect(ticket.paid, isTrue);
  });

  test('nombre del PNG sigue el formato y sanea el folio', () {
    expect(
      TicketImageExporter.fileNameFor('MOV-00000025'),
      'DulceGestion_Ticket_MOV-00000025.png',
    );
    expect(
      TicketImageExporter.fileNameFor('A/B C'),
      'DulceGestion_Ticket_A_B_C.png',
    );
  });

  test('progreso solo con estados reales del flujo', () {
    expect(
      OrderProgressStepper.currentStep(
        _order('CONFIRMADO', ['RECIBIDO', 'CONFIRMADO']),
      ),
      1,
    );
    expect(
      OrderProgressStepper.stepsFor('DOMICILIO').map((s) => s.$1),
      [
        'Recibido',
        'Confirmado',
        'Preparando',
        'Listo',
        'En camino',
        'Entregado',
      ],
    );
    // Cancelado: el avance se toma del historial registrado.
    expect(
      OrderProgressStepper.currentStep(
        _order('CANCELADO', ['RECIBIDO', 'CANCELADO']),
      ),
      0,
    );
  });

  test('catálogos SAT filtran por tipo de persona y cumplen el backend', () {
    final moral = SatCatalogs.regimesFor('MORAL').map((o) => o.code);
    expect(moral, contains('601'));
    expect(moral, isNot(contains('605')));
    expect(
      SatCatalogs.usesFor('MORAL').map((o) => o.code),
      isNot(contains('D01')),
    );
    for (final o in SatCatalogs.taxRegimes) {
      expect(RegExp(r'^[0-9]{3}$').hasMatch(o.code), isTrue);
    }
    for (final o in SatCatalogs.cfdiUses) {
      expect(RegExp(r'^[A-Z][0-9]{2}$').hasMatch(o.code), isTrue);
    }
  });

  testWidgets('PriceText muestra MXN más pequeño que el importe',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PriceText(
          money: Money.fromCentavos(128000),
          style: TextStyle(fontSize: 30),
        ),
      ),
    );
    expect(find.text(r'$1,280.00 MXN'), findsOneWidget);
    final rich = tester.widget<Text>(find.byType(Text));
    final spans = (rich.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.last.text, ' MXN');
    expect(spans.last.style!.fontSize, lessThan(30));
  });

  for (final paid in [true, false]) {
    testWidgets(
        'recibo blanco; pago confirmado solo si el backend lo '
        'confirma (paid=$paid)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CommercialReceipt(
                ticket: TicketRecord.fromJson(_ticketJson(paid: paid)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Pago confirmado'),
        paid ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Pago pendiente de confirmación'),
        paid ? findsNothing : findsOneWidget,
      );
      expect(find.text('¡Gracias por tu compra!'), findsOneWidget);
      expect(find.text('MOV-00000025'), findsOneWidget);
      expect(find.text('Mercado Pago'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text(r'$1,280.00 MXN'), findsOneWidget);
      final box = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(CommercialReceipt),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(box.color, Colors.white);
      expect(tester.takeException(), isNull);
    });
  }
}
