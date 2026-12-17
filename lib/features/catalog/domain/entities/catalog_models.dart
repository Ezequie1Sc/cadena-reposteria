import 'package:equatable/equatable.dart';
import '../../../../core/utils/money.dart';

class CategoryItem extends Equatable {
  const CategoryItem({
    required this.id,
    required this.name,
    this.description,
    this.active = true,
  });

  final int id;
  final String name;
  final String? description;
  final bool active;

  factory CategoryItem.fromJson(Map<String, dynamic> json) {
    return CategoryItem(
      id: (json['id'] as num).toInt(),
      name: json['nombre'] as String? ?? '',
      description: json['descripcion'] as String?,
      active: json['activo'] as bool? ?? true,
    );
  }

  @override
  List<Object?> get props => [id, name, description, active];
}

/// Producto disponible en el catálogo móvil de una sucursal (`GET /movil/sucursales/{id}/catalogo`).
class BranchProduct extends Equatable {
  const BranchProduct({
    required this.id,
    required this.name,
    required this.sku,
    required this.price,
    required this.stock,
    this.imageUrl,
    this.categoryId,
    this.description,
  });

  final int id;
  final String name;
  final String sku;
  final Money price;
  final int stock;
  final String? imageUrl;
  final int? categoryId;
  final String? description;

  factory BranchProduct.fromMobileCatalogJson(Map<String, dynamic> json) {
    return BranchProduct(
      id: (json['id'] as num).toInt(),
      name: json['nombre'] as String? ?? '',
      sku: json['sku'] as String? ?? '',
      price: Money.parse(json['precio']),
      stock: (json['cantidad'] as num?)?.toInt() ?? 0,
      imageUrl: json['imagen_url'] as String?,
    );
  }

  factory BranchProduct.fromProductDetailJson(
    Map<String, dynamic> json, {
    int stock = 1,
  }) {
    return BranchProduct(
      id: (json['id'] as num).toInt(),
      name: json['nombre'] as String? ?? '',
      sku: json['sku'] as String? ?? '',
      price: Money.parse(json['precio']),
      stock: stock,
      imageUrl: json['imagen_url'] as String?,
      categoryId: (json['categoria_id'] as num?)?.toInt(),
      description: json['descripcion'] as String?,
    );
  }

  BranchProduct copyWith({int? categoryId, String? description, int? stock}) {
    return BranchProduct(
      id: id,
      name: name,
      sku: sku,
      price: price,
      stock: stock ?? this.stock,
      imageUrl: imageUrl,
      categoryId: categoryId ?? this.categoryId,
      description: description ?? this.description,
    );
  }

  @override
  List<Object?> get props =>
      [id, name, sku, price, stock, imageUrl, categoryId, description];
}
