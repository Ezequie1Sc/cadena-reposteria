import 'package:dulcegestion_mobile/features/auth/domain/entities/session_profile.dart';
import 'package:dulcegestion_mobile/features/checkout/domain/entities/quotation.dart';
import 'package:dulcegestion_mobile/features/orders/domain/entities/order_tracking.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SessionProfile identifica correctamente el rol CLIENTE (rol_id = 3)',
      () {
    final client = SessionProfile.fromJson(const {
      'id': 10,
      'rol_id': 3,
      'rol': 'CLIENTE',
      'nombre': 'Ana',
      'apellido': 'Luna',
      'email': 'ana@example.org',
      'activo': true,
      'estado': 'ACTIVO',
      'cliente_id': 5,
    });
    expect(client.isClient, isTrue);
    expect(client.fullName, 'Ana Luna');

    final admin = SessionProfile.fromJson(const {
      'id': 1,
      'rol_id': 1,
      'rol': 'ADMINISTRADOR',
      'nombre': 'Admin',
      'apellido': 'Demo',
      'activo': true,
      'estado': 'ACTIVO',
    });
    expect(admin.isClient, isFalse);
  });

  test('Quotation y OrderTracking deserializan importes y eventos reales', () {
    final quote = Quotation.fromJson(const {
      'cotizacion_id': 99,
      'vence': '2030-01-01T12:00:00Z',
      'sucursal_id': 1,
      'modalidad': 'DOMICILIO',
      'metodo': 'SPEI',
      'subtotal': '450.00',
      'descuento': '0.00',
      'envio': '35.00',
      'total': '485.00',
      'distancia_km': '2.500',
      'productos': [
        {
          'producto_id': 7,
          'nombre': 'Pastel de chocolate',
          'cantidad': 1,
          'existencias': 4,
          'precio_unitario': '450.00',
          'importe': '450.00',
        },
      ],
    });
    expect(quote.total.toApiDecimal(), '485.00');
    expect(quote.items.single.name, 'Pastel de chocolate');

    final tracking = OrderTracking.fromJson(const {
      'pedido_id': 12,
      'folio': 'DG-0012',
      'estado': 'RECIBIDO',
      'estado_pago': 'PENDIENTE',
      'modalidad': 'RECOGIDA',
      'metodo': 'SPEI',
      'sucursal_id': 1,
      'subtotal': '450.00',
      'descuento': '0.00',
      'envio': '0.00',
      'total': '450.00',
      'ticket_id': null,
      'productos': <Map<String, Object?>>[],
      'historial': [
        {'estado': 'RECIBIDO', 'created_at': '2026-12-03T12:00:00Z'},
      ],
    });
    expect(tracking.canCustomerCancel, isTrue);
    expect(tracking.needsSpeiReference, isFalse);
    expect(
      OrderTracking.fromJson({
        'pedido_id': 12,
        'sucursal_id': 1,
        'metodo': 'SPEI',
        'estado_pago': 'SIN_PAGO',
      }).needsSpeiReference,
      isTrue,
    );
  });
}
