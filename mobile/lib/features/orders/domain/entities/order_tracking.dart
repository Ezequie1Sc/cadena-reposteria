import 'package:equatable/equatable.dart';
import '../../../../core/utils/money.dart';
import '../../../checkout/domain/entities/quotation.dart';

class OrderEventItem extends Equatable {
  const OrderEventItem({required this.status, required this.createdAt});

  final String status;
  final DateTime createdAt;

  factory OrderEventItem.fromJson(Map<String, dynamic> json) {
    return OrderEventItem(
      status: json['estado'] as String? ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  @override
  List<Object?> get props => [status, createdAt];
}

typedef BillingInfo = ({int saleId, int customerId, String? status});

BillingInfo? _billing(Object? value) {
  if (value is! Map<String, dynamic> || !value.containsKey('estado')) {
    return null;
  }
  final sale = value['venta_id'];
  final customer = value['cliente_id'];
  final state = value['estado'];
  if (sale is! int ||
      sale <= 0 ||
      customer is! int ||
      customer <= 0 ||
      !const {null, 'PENDIENTE', 'EMITIDA', 'CANCELADA'}.contains(state)) {
    return null;
  }
  return (saleId: sale, customerId: customer, status: state as String?);
}

class OrderTracking extends Equatable {
  const OrderTracking({
    required this.orderId,
    required this.folio,
    required this.status,
    required this.paymentStatus,
    required this.modality,
    required this.paymentMethod,
    required this.branchId,
    required this.items,
    required this.subtotal,
    required this.discount,
    required this.shipping,
    required this.total,
    required this.history,
    this.ticketId,
    this.billing,
    this.distanceKm,
    this.addressSummary,
    this.changeDue,
  });

  final int orderId;
  final String folio;
  final String status;
  final String paymentStatus;
  final String modality;
  final String paymentMethod;
  final int branchId;
  final List<PricedLine> items;
  final Money subtotal;
  final Money discount;
  final Money shipping;
  final Money total;
  final int? ticketId;
  final BillingInfo? billing;
  final double? distanceKm;
  final String? addressSummary;
  final Money? changeDue;
  final List<OrderEventItem> history;

  bool get canCustomerCancel =>
      (status == 'RECIBIDO' || status == 'PENDIENTE') &&
      !{'APROBADO', 'PAGADO', 'REEMBOLSADO', 'VENCIDO', 'CANCELADO'}
          .contains(paymentStatus);
  bool get needsSpeiReference =>
      paymentMethod == 'SPEI' &&
      paymentStatus == 'SIN_PAGO' &&
      status != 'CANCELADO';

  OrderTracking withConfirmedCancellation(DateTime? updatedAt) => OrderTracking(
        orderId: orderId,
        folio: folio,
        status: 'CANCELADO',
        paymentStatus: paymentStatus,
        modality: modality,
        paymentMethod: paymentMethod,
        branchId: branchId,
        items: items,
        subtotal: subtotal,
        discount: discount,
        shipping: shipping,
        total: total,
        ticketId: ticketId,
        billing: billing?.status == null ? null : billing,
        distanceKm: distanceKm,
        addressSummary: addressSummary,
        changeDue: changeDue,
        history: [
          ...history,
          if (updatedAt != null && !history.any((e) => e.status == 'CANCELADO'))
            OrderEventItem(status: 'CANCELADO', createdAt: updatedAt),
        ],
      );

  factory OrderTracking.fromJson(Map<String, dynamic> json) {
    final dom = json['domicilio'];
    String? addr;
    if (dom is Map<String, dynamic>) {
      final parts = [
        dom['calle'],
        dom['exterior'],
        dom['colonia'],
        dom['municipio'],
      ].where((e) => e != null && e.toString().isNotEmpty).join(', ');
      if (parts.isNotEmpty) addr = parts;
    }

    return OrderTracking(
      orderId: (json['pedido_id'] as num).toInt(),
      folio: json['folio'] as String? ?? '${json['pedido_id']}',
      status: json['estado'] as String? ?? '',
      paymentStatus: json['estado_pago'] as String? ?? '',
      modality: json['modalidad'] as String? ?? '',
      paymentMethod: json['metodo'] as String? ?? '',
      branchId: (json['sucursal_id'] as num).toInt(),
      items: (json['productos'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PricedLine.fromJson)
          .toList(),
      subtotal: Money.parse(json['subtotal']),
      discount: Money.parse(json['descuento']),
      shipping: Money.parse(json['envio']),
      total: Money.parse(json['total']),
      billing: _billing(json['facturacion']),
      ticketId: (json['ticket_id'] as num?)?.toInt(),
      distanceKm: double.tryParse(json['distancia_km']?.toString() ?? ''),
      addressSummary: addr,
      changeDue: json['cambio'] != null ? Money.parse(json['cambio']) : null,
      history: (json['historial'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OrderEventItem.fromJson)
          .toList(),
    );
  }

  @override
  List<Object?> get props =>
      [orderId, folio, status, paymentStatus, total, billing];
}

class TicketRecord extends Equatable {
  const TicketRecord({
    required this.id,
    required this.ticketNumber,
    required this.issuedAt,
    required this.branchName,
    required this.total,
    required this.paid,
    required this.notice,
    this.modality,
    this.shippingCost,
    this.paymentMethodName,
    this.productCount = 0,
  });

  final int id;
  final String ticketNumber;
  final DateTime issuedAt;
  final String branchName;
  final Money total;
  final bool paid;
  final String notice;
  final String? modality;
  final Money? shippingCost;

  /// Nombre del método del pago aprobado (catálogo `metodos` del backend).
  final String? paymentMethodName;

  /// Unidades vendidas según el detalle real de la venta.
  final int productCount;

  factory TicketRecord.fromJson(Map<String, dynamic> json) {
    final venta = json['venta'] as Map<String, dynamic>? ?? const {};
    final methods = json['metodos'] is Map
        ? (json['metodos'] as Map).map((k, v) => MapEntry('$k', '$v'))
        : const <String, String>{};
    final payments = (json['pagos'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final approved =
        payments.where((p) => p['estado'] == 'APROBADO').firstOrNull ??
            payments.firstOrNull;
    final methodName =
        approved == null ? null : methods['${approved['metodo_pago_id']}'];
    final units = (venta['detalles'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .fold<int>(
          0,
          (sum, d) => sum + ((d['cantidad'] as num?)?.toInt() ?? 0),
        );
    return TicketRecord(
      id: (json['id'] as num).toInt(),
      ticketNumber: json['numero_ticket'] as String? ?? '',
      issuedAt: DateTime.parse(json['fecha_emision'] as String),
      branchName: json['sucursal_nombre'] as String? ?? '',
      total: Money.parse(venta['total']),
      paid: json['pagado'] as bool? ?? false,
      notice: json['aviso'] as String? ??
          'Comprobante comercial. No es CFDI. Impuestos no desglosados.',
      modality: json['modalidad'] as String?,
      shippingCost:
          json['costo_envio'] != null ? Money.parse(json['costo_envio']) : null,
      paymentMethodName:
          methodName == null || methodName.trim().isEmpty ? null : methodName,
      productCount: units,
    );
  }

  @override
  List<Object?> get props => [id, ticketNumber, total, paid];
}
