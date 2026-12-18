import 'package:equatable/equatable.dart';
import '../../../../core/constants/role_constants.dart';

class SessionProfile extends Equatable {
  const SessionProfile({
    required this.id,
    required this.roleId,
    required this.role,
    required this.firstName,
    required this.lastName,
    required this.active,
    required this.status,
    this.username,
    this.email,
    this.phone,
    this.customerId,
    this.permissions = const [],
  });

  final int id;
  final int roleId;
  final String role;
  final String firstName;
  final String lastName;
  final String? username;
  final String? email;
  final String? phone;
  final bool active;
  final String status;
  final int? customerId;
  final List<String> permissions;

  bool get isClient => roleId == RoleConstants.clientRoleId;
  String get fullName => '$firstName $lastName'.trim();

  factory SessionProfile.fromJson(Map<String, dynamic> json) {
    return SessionProfile(
      id: (json['id'] as num).toInt(),
      roleId: (json['rol_id'] as num).toInt(),
      role: json['rol'] as String? ?? '',
      firstName: json['nombre'] as String? ?? '',
      lastName: json['apellido'] as String? ?? '',
      username: json['username'] as String?,
      email: json['email'] as String?,
      phone: json['telefono'] as String?,
      active: json['activo'] as bool? ?? false,
      status: json['estado'] as String? ?? 'ACTIVO',
      customerId: (json['cliente_id'] as num?)?.toInt(),
      permissions: (json['permisos'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  SessionProfile copyWith({
    String? firstName,
    String? lastName,
    String? phone,
    int? customerId,
  }) {
    return SessionProfile(
      id: id,
      roleId: roleId,
      role: role,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      username: username,
      email: email,
      phone: phone ?? this.phone,
      active: active,
      status: status,
      customerId: customerId ?? this.customerId,
      permissions: permissions,
    );
  }

  @override
  List<Object?> get props => [
        id,
        roleId,
        role,
        firstName,
        lastName,
        username,
        email,
        phone,
        active,
        status,
        customerId,
      ];
}
