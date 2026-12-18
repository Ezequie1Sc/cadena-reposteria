import 'package:equatable/equatable.dart';

/// Sesión persistente devuelta por `GET /auth/sessions` en FastAPI V3.5.0.
/// Solo expone campos reales del backend sin inventar dispositivo, IP ni ubicación.
class AuthSessionInfo extends Equatable {
  const AuthSessionInfo({
    required this.id,
    required this.createdAt,
    required this.lastActivityAt,
    required this.expiresAt,
  });

  final String id;
  final DateTime createdAt;
  final DateTime lastActivityAt;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt.toUtc());

  String get shortReference =>
      id.length <= 8 ? id : '${id.substring(0, 8).toUpperCase()}…';

  factory AuthSessionInfo.fromJson(Map<String, dynamic> json) {
    return AuthSessionInfo(
      id: json['id']?.toString() ?? '',
      createdAt: DateTime.parse(json['creada'] as String),
      lastActivityAt: DateTime.parse(json['ultima_actividad'] as String),
      expiresAt: DateTime.parse(json['vence'] as String),
    );
  }

  @override
  List<Object?> get props => [id, createdAt, lastActivityAt, expiresAt];
}

/// Señal controlada cuando `POST /auth/google` responde HTTP 409 porque el correo
/// ya existe con contraseña local y requiere vinculación explícita mediante
/// `POST /auth/google/link`.
class GoogleAccountLinkRequired implements Exception {
  const GoogleAccountLinkRequired({
    required this.nonce,
    required this.subject,
    required this.message,
    this.email,
  });

  final String nonce;
  final String subject;
  final String message;
  final String? email;

  @override
  String toString() => 'GoogleAccountLinkRequired($message)';
}
