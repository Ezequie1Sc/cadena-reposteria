import 'package:equatable/equatable.dart';
import '../../../../core/utils/money.dart';
import '../../../catalog/domain/entities/catalog_models.dart';

class CartItem extends Equatable {
  const CartItem({
    required this.productId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    this.imageUrl,
    this.maxStock,
  });

  final int productId;
  final String name;
  final Money unitPrice;
  final int quantity;
  final String? imageUrl;
  final int? maxStock;

  Money get lineTotal => unitPrice.multiply(quantity);

  factory CartItem.fromProduct(BranchProduct product, {int quantity = 1}) {
    return CartItem(
      productId: product.id,
      name: product.name,
      unitPrice: product.price,
      quantity: quantity,
      imageUrl: product.imageUrl,
      maxStock: product.stock > 0 ? product.stock : null,
    );
  }

  CartItem copyWith({int? quantity, Money? unitPrice, int? maxStock}) {
    return CartItem(
      productId: productId,
      name: name,
      unitPrice: unitPrice ?? this.unitPrice,
      quantity: quantity ?? this.quantity,
      imageUrl: imageUrl,
      maxStock: maxStock ?? this.maxStock,
    );
  }

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'name': name,
        'unitPriceCentavos': unitPrice.centavos,
        'quantity': quantity,
        'imageUrl': imageUrl,
        'maxStock': maxStock,
      };

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      productId: (json['productId'] as num).toInt(),
      name: json['name'] as String? ?? '',
      unitPrice: Money.fromCentavos((json['unitPriceCentavos'] as num).toInt()),
      quantity: (json['quantity'] as num).toInt(),
      imageUrl: json['imageUrl'] as String?,
      maxStock: (json['maxStock'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props =>
      [productId, name, unitPrice, quantity, imageUrl, maxStock];
}
