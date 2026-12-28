import 'package:equatable/equatable.dart';

class CustomerAddress extends Equatable {
  const CustomerAddress({
    required this.id,
    required this.customerId,
    required this.alias,
    required this.recipient,
    required this.phone,
    required this.street,
    required this.exteriorNumber,
    required this.neighborhood,
    required this.municipality,
    required this.stateName,
    required this.postalCode,
    required this.latitude,
    required this.longitude,
    required this.isDefault,
    this.interiorNumber,
    this.references,
  });

  final int id;
  final int customerId;
  final String alias;
  final String recipient;
  final String phone;
  final String street;
  final String exteriorNumber;
  final String? interiorNumber;
  final String neighborhood;
  final String municipality;
  final String stateName;
  final String postalCode;
  final String? references;
  final double latitude;
  final double longitude;
  final bool isDefault;

  /// Calle y número para la línea principal de una tarjeta compacta.
  String get streetLine {
    final number = exteriorNumber.trim();
    final interior = interiorNumber?.trim() ?? '';
    return [
          street.trim(),
          if (number.isNotEmpty) number,
          if (interior.isNotEmpty) 'Int. $interior',
        ].join(' ') +
        (neighborhood.trim().isEmpty ? '' : ', ${neighborhood.trim()}');
  }

  /// Municipio, estado y código postal.
  String get areaLine => [
        municipality.trim(),
        stateName.trim(),
        postalCode.trim(),
      ].where((part) => part.isNotEmpty).join(', ');

  AddressKind get kind => AddressKind.fromAlias(alias);

  CustomerAddress copyWith({bool? isDefault}) => CustomerAddress(
        id: id,
        customerId: customerId,
        alias: alias,
        recipient: recipient,
        phone: phone,
        street: street,
        exteriorNumber: exteriorNumber,
        interiorNumber: interiorNumber,
        neighborhood: neighborhood,
        municipality: municipality,
        stateName: stateName,
        postalCode: postalCode,
        references: references,
        latitude: latitude,
        longitude: longitude,
        isDefault: isDefault ?? this.isDefault,
      );

  String get formattedLine {
    final extInt = interiorNumber != null && interiorNumber!.isNotEmpty
        ? '$exteriorNumber Int. $interiorNumber'
        : exteriorNumber;
    return '$street #$extInt, $neighborhood, $municipality, $stateName, C.P. $postalCode';
  }

  factory CustomerAddress.fromJson(Map<String, dynamic> json) {
    final d = (json['datos'] as Map<String, dynamic>? ?? const {});
    return CustomerAddress(
      id: (json['id'] as num).toInt(),
      customerId: (json['cliente_id'] as num).toInt(),
      alias: d['alias']?.toString() ?? 'Domicilio',
      recipient: d['destinatario']?.toString() ?? '',
      phone: d['telefono']?.toString() ?? '',
      street: d['calle']?.toString() ?? '',
      exteriorNumber: d['exterior']?.toString() ?? '',
      interiorNumber: d['interior']?.toString(),
      neighborhood: d['colonia']?.toString() ?? '',
      municipality: d['municipio']?.toString() ?? '',
      stateName: d['estado']?.toString() ?? '',
      postalCode: d['codigo_postal']?.toString() ?? '',
      references: d['referencias']?.toString(),
      latitude: double.tryParse(d['latitud']?.toString() ?? '') ?? 0,
      longitude: double.tryParse(d['longitud']?.toString() ?? '') ?? 0,
      isDefault: json['predeterminada'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toPayload() => {
        'alias': alias.trim(),
        'destinatario': recipient.trim(),
        'telefono': phone.trim(),
        'calle': street.trim(),
        'exterior': exteriorNumber.trim(),
        if (interiorNumber != null && interiorNumber!.trim().isNotEmpty)
          'interior': interiorNumber!.trim(),
        'colonia': neighborhood.trim(),
        'municipio': municipality.trim(),
        'estado': stateName.trim(),
        'codigo_postal': postalCode.trim(),
        if (references != null && references!.trim().isNotEmpty)
          'referencias': references!.trim(),
        'latitud': latitude.toStringAsFixed(6),
        'longitud': longitude.toStringAsFixed(6),
        'predeterminada': isDefault,
      };

  @override
  List<Object?> get props => [
        id,
        customerId,
        alias,
        recipient,
        phone,
        street,
        exteriorNumber,
        interiorNumber,
        neighborhood,
        municipality,
        stateName,
        postalCode,
        references,
        latitude,
        longitude,
        isDefault,
      ];
}

/// Tipo visual del domicilio derivado de su alias (Casa, Trabajo u Otro).
enum AddressKind {
  home('Casa'),
  work('Trabajo'),
  other('Otro');

  const AddressKind(this.label);
  final String label;

  static AddressKind fromAlias(String alias) {
    final value = alias.trim().toLowerCase();
    if (value.startsWith('casa') || value.contains('hogar')) return home;
    if (value.startsWith('trabajo') ||
        value.contains('oficina') ||
        value.contains('negocio')) {
      return work;
    }
    return other;
  }
}
