import 'dart:convert';

import '../../../core/config/app_config.dart';
import '../../../core/storage/secure_storage_service.dart';

enum FinancialOperationType {
  nativePayment('native_payment'),
  cardEnrollment('card_enrollment');

  const FinancialOperationType(this.wireValue);
  final String wireValue;

  static FinancialOperationType fromWire(String raw) {
    return values.firstWhere((e) => e.wireValue == raw);
  }
}

enum RecoveryEntryStatus {
  pending('pending'),
  uncertain('uncertain'),
  revision('revision'),
  resolved('resolved');

  const RecoveryEntryStatus(this.wireValue);
  final String wireValue;

  static RecoveryEntryStatus fromWire(String raw) {
    for (final v in RecoveryEntryStatus.values) {
      if (v.wireValue == raw) return v;
    }
    throw const FormatException('Estado desconocido');
  }
}

/// Entrada persistente de recuperación financiera (V3.2.2).
///
/// NUNCA almacena PAN, CVV, token de tarjeta, Access Token ni contraseñas.
class FinancialRecoveryEntry {
  const FinancialRecoveryEntry({
    this.schemaVersion = 1,
    required this.idempotencyKey,
    required this.operationType,
    required this.accountId,
    required this.environment,
    required this.apiBaseUrl,
    required this.createdAt,
    this.orderId,
    this.paymentId,
    this.financialContext,
    this.previousIdempotencyKey,
    this.status = RecoveryEntryStatus.pending,
  });

  final int schemaVersion;
  final String idempotencyKey;
  final FinancialOperationType operationType;
  final int accountId;
  final String environment;
  final String apiBaseUrl;
  final DateTime createdAt;
  final int? orderId;
  final int? paymentId;
  final String? financialContext;
  final String? previousIdempotencyKey;
  final RecoveryEntryStatus status;

  bool get isUncertain =>
      status == RecoveryEntryStatus.uncertain ||
      status == RecoveryEntryStatus.revision;

  FinancialRecoveryEntry copyWith({
    int? paymentId,
    String? financialContext,
    String? previousIdempotencyKey,
    RecoveryEntryStatus? status,
  }) =>
      FinancialRecoveryEntry(
        schemaVersion: schemaVersion,
        idempotencyKey: idempotencyKey,
        operationType: operationType,
        accountId: accountId,
        environment: environment,
        apiBaseUrl: apiBaseUrl,
        createdAt: createdAt,
        orderId: orderId,
        paymentId: paymentId ?? this.paymentId,
        financialContext: financialContext ?? this.financialContext,
        previousIdempotencyKey:
            previousIdempotencyKey ?? this.previousIdempotencyKey,
        status: status ?? this.status,
      );

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'idempotencyKey': idempotencyKey,
        'operationType': operationType.wireValue,
        'accountId': accountId,
        'environment': environment,
        'apiBaseUrl': apiBaseUrl,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'orderId': orderId,
        'paymentId': paymentId,
        'financialContext': financialContext,
        'previousIdempotencyKey': previousIdempotencyKey,
        'status': status.wireValue,
      };

  factory FinancialRecoveryEntry.fromJson(Map<String, dynamic> json) {
    return FinancialRecoveryEntry(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      idempotencyKey: (json['idempotencyKey'] as String? ?? '').trim(),
      operationType: FinancialOperationType.fromWire(
        json['operationType'] as String? ?? '',
      ),
      accountId: (json['accountId'] as num).toInt(),
      environment: (json['environment'] as String? ?? '').trim(),
      apiBaseUrl: (json['apiBaseUrl'] as String? ?? '').trim(),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now().toUtc(),
      orderId: (json['orderId'] as num?)?.toInt(),
      paymentId: (json['paymentId'] as num?)?.toInt(),
      financialContext: (json['financialContext'] as String?)?.trim(),
      previousIdempotencyKey:
          (json['previousIdempotencyKey'] as String?)?.trim(),
      status: RecoveryEntryStatus.fromWire(json['status'] as String? ?? ''),
    );
  }
}

/// Journal financiero persistente aislado por ambiente, API y cuenta.
///
/// Debe persistirse ANTES de ejecutar cualquier POST financiero mutable.
/// Nunca se elimina automáticamente al cerrar sesión ni ante operaciones inciertas.
class FinancialRecoveryJournal {
  FinancialRecoveryJournal(
    this._storage,
    this.accountId, {
    String? environmentOverride,
    String? apiBaseUrlOverride,
  })  : _environment = environmentOverride ?? AppConfig.envName,
        _apiBaseUrl = apiBaseUrlOverride ?? AppConfig.apiBaseUrl;

  final SecureStorageService _storage;
  final int accountId;
  final String _environment;
  final String _apiBaseUrl;

  static Future<void>? _queue;

  String get _storageKey =>
      'financial_recovery.v1.${Uri.encodeComponent(_environment)}.${Uri.encodeComponent(_apiBaseUrl)}.$accountId';

  Future<T> _serialized<T>(Future<T> Function() action) {
    final next = (_queue ?? Future<void>.value()).then((_) => action());
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _queue = tail;
    return next.whenComplete(() {
      if (identical(_queue, tail)) _queue = null;
    });
  }

  Future<List<FinancialRecoveryEntry>> listAll() =>
      _serialized(_readRawUnlocked);

  static bool validId(String key) => RegExp(
        r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
      ).hasMatch(key);
  String get environment => _environment;
  String get apiBaseUrl => _apiBaseUrl;
  void _validate(FinancialRecoveryEntry e) {
    if (!AppConfig.validateEnvironment(
          envOverride: _environment,
          urlOverride: _apiBaseUrl,
        ).isValid ||
        e.environment != _environment ||
        e.apiBaseUrl != _apiBaseUrl ||
        accountId <= 0 ||
        e.accountId != accountId ||
        e.schemaVersion != 1 ||
        !validId(e.idempotencyKey) ||
        (e.paymentId ?? 1) <= 0 ||
        (e.operationType == FinancialOperationType.nativePayment
            ? (e.orderId ?? 0) <= 0
            : e.orderId != null || e.paymentId != null)) {
      throw const FormatException('Referencia financiera incompatible');
    }
  }

  Future<void> recordBeforePost(
    FinancialRecoveryEntry entry, {
    String? replaces,
  }) =>
      _serialized(() async {
        _validate(entry);
        final current = await _readRawUnlocked();
        if (replaces != null) {
          final previous =
              current.singleWhere((e) => e.idempotencyKey == replaces);
          if (previous.orderId == null ||
              previous.orderId != entry.orderId ||
              previous.status != RecoveryEntryStatus.revision ||
              previous.idempotencyKey == entry.idempotencyKey) {
            throw StateError('Intento anterior incompatible');
          }
          current.remove(previous);
        }
        if (entry.status != RecoveryEntryStatus.pending ||
            current.any(
              (e) =>
                  e.idempotencyKey == entry.idempotencyKey ||
                  (e.operationType == entry.operationType &&
                      e.orderId == entry.orderId),
            )) {
          throw StateError('Operación existente');
        }
        await _writeRawUnlocked([entry, ...current]);
      });

  Future<void> updateStatus(
    String idempotencyKey, {
    required RecoveryEntryStatus status,
    int? paymentId,
  }) =>
      _serialized(() async {
        final current = await _readRawUnlocked();
        final idx =
            current.indexWhere((e) => e.idempotencyKey == idempotencyKey);
        if (idx < 0 ||
            current[idx].status == RecoveryEntryStatus.resolved ||
            (current[idx].paymentId != null &&
                paymentId != null &&
                current[idx].paymentId != paymentId)) {
          throw StateError('Transición inválida');
        }
        current[idx] = current[idx].copyWith(
          status: status,
          paymentId: paymentId,
        );
        await _writeRawUnlocked(current);
      });

  /// Cierra la entrada únicamente cuando el backend confirma estado terminal seguro.
  Future<void> closeConfirmed(String idempotencyKey) => _serialized(() async {
        final current = await _readRawUnlocked();
        current.removeWhere((e) => e.idempotencyKey == idempotencyKey);
        await _writeRawUnlocked(current);
      });

  /// REC-01: Reemplazo atómico del UUID cerrado (`CERRADA_SIN_ENVIO`) por un
  /// UUID nuevo únicamente tras consentimiento explícito del usuario,
  /// conservando la referencia histórica (`previousIdempotencyKey`).
  Future<FinancialRecoveryEntry> replaceAtomicallyAfterConsent({
    required String previousIdempotencyKey,
    required String newIdempotencyKey,
    required String financialContext,
    required bool explicitUserConsent,
  }) =>
      _serialized(() async {
        if (!explicitUserConsent) {
          throw StateError(
            'Se requiere consentimiento explícito antes de reemplazar el UUID.',
          );
        }
        if (newIdempotencyKey.trim().isEmpty ||
            newIdempotencyKey.trim() == previousIdempotencyKey.trim()) {
          throw ArgumentError('El nuevo Idempotency-Key debe ser distinto.');
        }
        if (!validId(newIdempotencyKey.trim())) {
          throw ArgumentError('El nuevo Idempotency-Key debe ser UUID v4.');
        }
        final current = await _readRawUnlocked();
        final idx = current
            .indexWhere((e) => e.idempotencyKey == previousIdempotencyKey);
        if (idx < 0) {
          throw StateError('No existe registro previo para reemplazar.');
        }
        final prev = current[idx];
        // Nunca sustituir el contexto de una intención previa ni reutilizar
        // una clave ya concluida o una clave en uso por otra entrada.
        if (prev.status == RecoveryEntryStatus.resolved ||
            (prev.financialContext != null &&
                prev.financialContext != financialContext.trim()) ||
            current.any((e) => e.idempotencyKey == newIdempotencyKey.trim())) {
          throw StateError('Intento anterior incompatible');
        }
        final replacement = FinancialRecoveryEntry(
          schemaVersion: 1,
          idempotencyKey: newIdempotencyKey.trim(),
          operationType: prev.operationType,
          accountId: prev.accountId,
          environment: prev.environment,
          apiBaseUrl: prev.apiBaseUrl,
          createdAt: DateTime.now().toUtc(),
          orderId: prev.orderId,
          financialContext: financialContext.trim(),
          previousIdempotencyKey: prev.idempotencyKey,
          status: RecoveryEntryStatus.pending,
        );
        current[idx] = replacement;
        await _writeRawUnlocked(current);
        return replacement;
      });

  Future<FinancialRecoveryEntry?> findPendingForOrder(int orderId) async {
    final entries = await listAll();
    for (final e in entries) {
      if (e.operationType == FinancialOperationType.nativePayment &&
          e.orderId == orderId &&
          e.status != RecoveryEntryStatus.resolved) {
        return e;
      }
    }
    return null;
  }

  Future<List<FinancialRecoveryEntry>> _readRawUnlocked() async {
    final raw = await _storage.readReference(_storageKey);
    if (raw == null) return [];
    // Cuarentena en sitio. No reescribir ni descartar fragmentos válidos.
    try {
      final rows = jsonDecode(raw) as List;
      final ids = <String>{};
      return rows.map((row) {
        final e = FinancialRecoveryEntry.fromJson(row as Map<String, dynamic>);
        _validate(e);
        final canonical = e.toJson();
        if (!ids.add(e.idempotencyKey) ||
            row.length != canonical.length ||
            canonical.entries.any(
              (pair) =>
                  !row.containsKey(pair.key) ||
                  jsonEncode(row[pair.key]) != jsonEncode(pair.value),
            )) {
          throw const FormatException();
        }
        return e;
      }).toList();
    } catch (_) {
      throw const FormatException('Journal bloqueado. Solicita conciliación.');
    }
  }

  Future<void> _writeRawUnlocked(List<FinancialRecoveryEntry> entries) async {
    for (final e in entries) {
      _validate(e);
    }
    final encoded = jsonEncode(entries.map((e) => e.toJson()).toList());
    await _storage.writeReference(_storageKey, encoded);
    if (await _storage.readReference(_storageKey) != encoded) {
      throw StateError('No se confirmó el almacenamiento');
    }
  }
}
