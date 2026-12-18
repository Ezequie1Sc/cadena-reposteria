import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../storage/secure_storage_service.dart';

/// Operación comercial pendiente persistida para recuperación segura ante desconexiones.
class PendingCommercialOperation {
  const PendingCommercialOperation({
    required this.idempotencyKey,
    required this.operationType,
    required this.resourceReferenceId,
    required this.createdAtIso,
  });

  final String idempotencyKey;
  final String operationType;
  final int resourceReferenceId;
  final String createdAtIso;

  Map<String, dynamic> toJson() => {
        'idempotencyKey': idempotencyKey,
        'operationType': operationType,
        'resourceReferenceId': resourceReferenceId,
        'createdAtIso': createdAtIso,
      };

  factory PendingCommercialOperation.fromJson(Map<String, dynamic> json) {
    return PendingCommercialOperation(
      idempotencyKey: json['idempotencyKey'] as String,
      operationType: json['operationType'] as String,
      resourceReferenceId: (json['resourceReferenceId'] as num).toInt(),
      createdAtIso: json['createdAtIso'] as String,
    );
  }
}

/// Gestiona llaves `Idempotency-Key` (8–100 caracteres, `^[A-Za-z0-9_.:-]+$`).
/// Conserva la misma llave al reintentar la misma cotización o pago tras una falla ambigua.
class IdempotencyManager {
  IdempotencyManager({
    required SecureStorageService secureStorage,
    Uuid? uuid,
  })  : _secureStorage = secureStorage,
        _uuid = uuid ?? const Uuid();

  final SecureStorageService _secureStorage;
  final Uuid _uuid;

  String _generateKey(String prefix) {
    final raw = _uuid.v4().replaceAll('-', '');
    return 'dg-$prefix-$raw';
  }

  Future<String> getOrCreateCheckoutKey(int quotationId) async {
    final existing = await readPendingCheckout();
    if (existing != null && existing.resourceReferenceId == quotationId) {
      return existing.idempotencyKey;
    }
    final key = _generateKey('chk-$quotationId');
    final op = PendingCommercialOperation(
      idempotencyKey: key,
      operationType: 'CHECKOUT',
      resourceReferenceId: quotationId,
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    await _secureStorage.savePendingCheckoutJson(jsonEncode(op.toJson()));
    return key;
  }

  Future<PendingCommercialOperation?> readPendingCheckout() async {
    final raw = await _secureStorage.readPendingCheckoutJson();
    if (raw == null || raw.isEmpty) return null;
    try {
      return PendingCommercialOperation.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPendingCheckout() => _secureStorage.clearPendingCheckout();

  Future<String> getOrCreatePaymentKey(int orderId) async {
    final existing = await readPendingPayment();
    if (existing != null && existing.resourceReferenceId == orderId) {
      return existing.idempotencyKey;
    }
    final key = _generateKey('pay-$orderId');
    final op = PendingCommercialOperation(
      idempotencyKey: key,
      operationType: 'SPEI_PAYMENT',
      resourceReferenceId: orderId,
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    await _secureStorage.savePendingPaymentJson(jsonEncode(op.toJson()));
    return key;
  }

  Future<PendingCommercialOperation?> readPendingPayment() async {
    final raw = await _secureStorage.readPendingPaymentJson();
    if (raw == null || raw.isEmpty) return null;
    try {
      return PendingCommercialOperation.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPendingPayment() => _secureStorage.clearPendingPayment();
}
