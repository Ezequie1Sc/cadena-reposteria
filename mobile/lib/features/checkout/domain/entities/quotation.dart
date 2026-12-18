import 'package:equatable/equatable.dart';
import '../../../../core/utils/money.dart';

class PricedLine extends Equatable {
  const PricedLine({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.availableStock,
    required this.unitPrice,
    required this.amount,
  });

  final int productId;
  final String name;
  final int quantity;
  final int availableStock;
  final Money unitPrice;
  final Money amount;

  factory PricedLine.fromJson(Map<String, dynamic> json) {
    return PricedLine(
      productId: (json['producto_id'] as num).toInt(),
      name: json['nombre'] as String? ?? '',
      quantity: (json['cantidad'] as num).toInt(),
      availableStock: (json['existencias'] as num?)?.toInt() ?? 0,
      unitPrice: Money.parse(json['precio_unitario']),
      amount: Money.parse(json['importe']),
    );
  }

  @override
  List<Object?> get props =>
      [productId, name, quantity, availableStock, unitPrice, amount];
}

class Quotation extends Equatable {
  const Quotation({
    required this.quotationId,
    required this.expiresAt,
    required this.branchId,
    required this.modality,
    required this.paymentMethod,
    required this.items,
    required this.subtotal,
    required this.discount,
    required this.shipping,
    required this.total,
    this.distanceKm,
  });

  final int quotationId;
  final DateTime expiresAt;
  final int branchId;
  final String modality;
  final String paymentMethod;
  final List<PricedLine> items;
  final Money subtotal;
  final Money discount;
  final Money shipping;
  final Money total;
  final double? distanceKm;

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt.toUtc());

  factory Quotation.fromJson(Map<String, dynamic> json) {
    return Quotation(
      quotationId: (json['cotizacion_id'] as num).toInt(),
      expiresAt: DateTime.parse(json['vence'] as String),
      branchId: (json['sucursal_id'] as num).toInt(),
      modality: json['modalidad'] as String? ?? 'RECOGIDA',
      paymentMethod: json['metodo'] as String? ?? 'SPEI',
      items: (json['productos'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PricedLine.fromJson)
          .toList(),
      subtotal: Money.parse(json['subtotal']),
      discount: Money.parse(json['descuento']),
      shipping: Money.parse(json['envio']),
      total: Money.parse(json['total']),
      distanceKm: double.tryParse(json['distancia_km']?.toString() ?? ''),
    );
  }

  @override
  List<Object?> get props =>
      [quotationId, branchId, modality, paymentMethod, total];
}
