import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/features/orders/data/export/ticket_image_exporter.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/screens/ticket_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeExporter extends TicketImageExporter {
  _FakeExporter({this.saveError, this.openError});

  final PlatformException? saveError;
  final PlatformException? openError;
  final opened = <String>[];

  @override
  Future<Uint8List> capture(GlobalKey boundaryKey) async =>
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);

  @override
  Future<String?> save(Uint8List bytes, String fileName) async {
    if (saveError != null) throw saveError!;
    return 'content://media/external/images/media/7';
  }

  @override
  Future<void> open(String uri) async {
    if (openError != null) throw openError!;
    opened.add(uri);
  }
}

final _ticket = TicketRecord.fromJson({
  'id': 5,
  'numero_ticket': 'MOV-00000025',
  'fecha_emision': '2026-12-22T22:57:00Z',
  'sucursal_nombre': 'Sucursal QA',
  'pagado': true,
  'aviso': 'Demo',
  'venta': {'total': '10.00', 'detalles': <Map<String, dynamic>>[]},
});

Future<void> _pump(WidgetTester tester, _FakeExporter exporter) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ticketDetailProvider(5).overrideWith((ref) async => _ticket),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: TicketScreen(ticketId: 5, exporter: exporter),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  testWidgets('descarga correcta muestra la hoja y no se cierra sola',
      (tester) async {
    final exporter = _FakeExporter();
    await _pump(tester, exporter);
    await tester.tap(find.text('Descargar ticket'));
    await tester.pumpAndSettle();

    expect(find.text('¡Ticket descargado!'), findsOneWidget);
    expect(
      find.text('Tu comprobante se ha guardado correctamente.'),
      findsOneWidget,
    );
    expect(find.text('DulceGestion_Ticket_MOV-00000025'), findsOneWidget);
    expect(find.text('Imagen PNG'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    expect(find.text('¡Ticket descargado!'), findsOneWidget);

    await tester.tap(find.text('Abrir imagen'));
    await tester.pumpAndSettle();
    expect(exporter.opened, ['content://media/external/images/media/7']);

    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('¡Ticket descargado!'), findsNothing);
  });

  testWidgets('si falla el guardado no hay confirmación', (tester) async {
    await _pump(
      tester,
      _FakeExporter(saveError: PlatformException(code: 'failed')),
    );
    await tester.tap(find.text('Descargar ticket'));
    await tester.pumpAndSettle();
    expect(find.text('¡Ticket descargado!'), findsNothing);
    expect(find.text('No se pudo guardar el ticket'), findsOneWidget);
  });

  testWidgets('sin app compatible se informa y la descarga se conserva',
      (tester) async {
    await _pump(
      tester,
      _FakeExporter(openError: PlatformException(code: 'no_app')),
    );
    await tester.tap(find.text('Descargar ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir imagen'));
    await tester.pumpAndSettle();
    expect(find.text('No hay una app para abrir imágenes'), findsOneWidget);
    expect(find.text('¡Ticket descargado!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });
}
