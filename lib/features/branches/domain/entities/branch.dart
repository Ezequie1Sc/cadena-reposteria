import 'package:equatable/equatable.dart';

class Branch extends Equatable {
  const Branch({
    required this.id,
    required this.name,
    required this.code,
    required this.address,
    required this.city,
    required this.stateName,
    required this.active,
    this.postalCode,
    this.phone,
    this.latitude,
    this.longitude,
  });

  final int id;
  final String name;
  final String code;
  final String address;
  final String city;
  final String stateName;
  final String? postalCode;
  final String? phone;
  final double? latitude;
  final double? longitude;
  final bool active;

  String get fullAddress {
    final cp = postalCode != null && postalCode!.isNotEmpty
        ? ', C.P. $postalCode'
        : '';
    return '$address, $city, $stateName$cp';
  }

  factory Branch.fromJson(Map<String, dynamic> json) {
    return Branch(
      id: (json['id'] as num).toInt(),
      name: json['nombre'] as String? ?? '',
      code: json['codigo'] as String? ?? '',
      address: json['direccion'] as String? ?? '',
      city: json['ciudad'] as String? ?? '',
      stateName: json['estado'] as String? ?? '',
      postalCode: json['codigo_postal'] as String?,
      phone: json['telefono'] as String?,
      latitude: double.tryParse(json['latitud']?.toString() ?? ''),
      longitude: double.tryParse(json['longitud']?.toString() ?? ''),
      active: json['activo'] as bool? ?? true,
    );
  }

  @override
  List<Object?> get props => [id, name, code, address, city, stateName, active];
}

class NearbyBranch extends Equatable {
  const NearbyBranch({
    required this.id,
    required this.name,
    required this.distanceKm,
    required this.distanceTypeNote,
  });

  final int id;
  final String name;
  final double distanceKm;
  final String distanceTypeNote;

  factory NearbyBranch.fromJson(Map<String, dynamic> json) {
    return NearbyBranch(
      id: (json['id'] as num).toInt(),
      name: json['nombre'] as String? ?? '',
      distanceKm: (json['distancia_km'] as num).toDouble(),
      distanceTypeNote: json['tipo_distancia'] as String? ??
          'Geodésica; no es distancia por carretera ni cobertura de reparto',
    );
  }

  @override
  List<Object?> get props => [id, name, distanceKm];
}
