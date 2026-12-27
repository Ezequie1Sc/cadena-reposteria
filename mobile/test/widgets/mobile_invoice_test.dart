import 'package:dio/dio.dart';
import 'package:dulcegestion_mobile/app/theme/app_theme.dart';
import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:dulcegestion_mobile/features/orders/data/repositories/orders_repository.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/providers/orders_provider.dart';
import 'package:dulcegestion_mobile/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.authenticated(
        SessionProfile(
          id: 3,
          roleId: 3,
          role: 'CLIENTE',
          firstName: 'Ana',
          lastName: 'Pérez',
          active: true,
          status: 'ACTIVO',
          customerId: 10,
          email: 'ana@example.com',
        ),
      );
}

Map<String, dynamic> order(Object? billing) => {
      'pedido_id': 9,
      'estado': 'ENTREGADO',
      'estado_pago': 'APROBADO',
      'modalidad': 'RECOGIDA',
      'metodo': 'SPEI',
      'sucursal_id': 1,
      'subtotal': '60',
      'descuento': '0',
      'envio': '0',
      'total': '60',
      'facturacion': billing,
    };

void main() {
  test('Solo se muestra facturación con datos completos del servidor', () {
    for (final billing in [
      null,
      {'venta_id': 1, 'cliente_id': 10},
      {'venta_id': 1, 'cliente_id': 10, 'estado': 'DESCONOCIDA'},
    ]) {
      expect(OrderTracking.fromJson(order(billing)).billing, isNull);
    }
    for (final state in ['PENDIENTE', 'EMITIDA', 'CANCELADA']) {
      final billing = {'venta_id': 1, 'cliente_id': 10, 'estado': state};
      expect(OrderTracking.fromJson(order(billing)).billing?.status, state);
    }
  });

  for (final lost in [false, true]) {
    testWidgets('Solicitud desde pedido con respuesta perdida = $lost',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final calls = <RequestOptions>[];
      final billing = <String, dynamic>{
        'venta_id': 17,
        'cliente_id': 10,
        'estado': null,
      };
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, handler) {
            if (r.method == 'POST') {
              calls.add(r);
              billing['estado'] = 'PENDIENTE';
              if (lost) {
                handler.reject(
                  DioException(
                    requestOptions: r,
                    type: DioExceptionType.receiveTimeout,
                  ),
                );
                return;
              }
            }
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: r,
                statusCode: r.method == 'POST' ? 201 : 200,
                data:
                    r.method == 'POST' ? {'id': 7, ...billing} : order(billing),
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_Auth.new),
            ordersRepositoryProvider.overrideWithValue(OrdersRepository(dio)),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const OrderDetailScreen(orderId: 9),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final button = find.text(label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await tap('Solicitar factura');
      await tap('Enviar solicitud');
      expect(calls, isEmpty);
      // V5: RFC, nombre, código postal y dirección son campos de texto;
      // régimen fiscal y uso de CFDI se eligen de los catálogos del SAT.
      const values = [
        'xaxx010101000',
        'Ana Pérez',
        '01234',
        'Calle de prueba 1',
      ];
      for (var i = 0; i < values.length; i++) {
        final field = find.byType(TextFormField).at(i);
        await tester.ensureVisible(field);
        await tester.enterText(field, values[i]);
      }
      Future<void> pick(String placeholder, String code) async {
        await tap(placeholder);
        await tester.scrollUntilVisible(
          find.text(code),
          80,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text(code).last);
        await tester.pumpAndSettle();
      }

      await pick('Seleccionar régimen', '616');
      await pick('Seleccionar uso de CFDI', 'G03');
      await tap('Enviar solicitud');
      expect(calls.single.path, '/facturas');
      expect(calls.single.headers['Idempotency-Key'], isNotEmpty);
      expect(calls.single.followRedirects, isFalse);
      expect(calls.single.data, {
        'venta_id': 17,
        'cliente_id': 10,
        'rfc': 'XAXX010101000',
        'razon_social': 'Ana Pérez',
        'regimen_fiscal': '616',
        'tipo_persona': 'FISICA',
        'direccion_fiscal': 'Calle de prueba 1',
        'codigo_postal_fiscal': '01234',
        'uso_cfdi': 'G03',
        'email_fiscal': 'ana@example.com',
      });
      expect(find.text('Factura pendiente de emisión'), findsOneWidget);
      expect(find.text('Solicitar factura'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });
  }
}
