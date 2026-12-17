import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../shared/providers/core_providers.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/entities/saved_card.dart';
import '../domain/services/payment_gateway_adapter.dart';
import 'financial_recovery_journal.dart';

final financialCoordinatorProvider = Provider<FinancialCoordinator>((ref) {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated) throw StateError('Sesión requerida');
  final store = ref.watch(secureStorageServiceProvider);
  final generation = store.generation;
  var active = true;
  ref.onDispose(() => active = false);
  return FinancialCoordinator(
    FinancialRecoveryJournal(store, auth.profile!.id),
    ref.watch(paymentGatewayAdapterProvider),
    ref.watch(nativePaymentBridgeProvider),
    () =>
        active &&
        store.generation == generation &&
        identical(ref.read(authProvider), auth),
  );
});

enum PaymentOutcome { ready, review, approved, retry, cancelled }

class FinancialCoordinator {
  FinancialCoordinator(this.journal, this.gateway, this.bridge, this.current);
  final FinancialRecoveryJournal journal;
  final PaymentGatewayAdapter gateway;
  final NativePaymentBridge bridge;
  final bool Function() current;
  static final _active = <String>{};

  void check() {
    if (!current()) throw StateError('Sesión expirada');
  }

  Future<T> _exclusive<T>(int? order, Future<T> Function() action) async {
    check();
    final lock = '${journal.environment}.${journal.accountId}.$order';
    if (!_active.add(lock)) throw StateError('Operación en curso');
    try {
      final value = await action();
      check();
      return value;
    } finally {
      _active.remove(lock);
    }
  }

  Future<FinancialRecoveryEntry> _record(
    int? order, {
    String? replaces,
    String? context,
  }) async {
    check();
    final entry = FinancialRecoveryEntry(
      idempotencyKey: const Uuid().v4(),
      operationType: order == null
          ? FinancialOperationType.cardEnrollment
          : FinancialOperationType.nativePayment,
      accountId: journal.accountId,
      environment: journal.environment,
      apiBaseUrl: journal.apiBaseUrl,
      financialContext: context,
      createdAt: DateTime.now().toUtc(),
      orderId: order,
    );
    await journal.recordBeforePost(entry, replaces: replaces);
    check();
    return entry;
  }

  Future<({String token, String brand, CardPaymentType type})?> _capture(
    String mode, {
    String? cardId,
    String amount = '',
  }) async {
    check();
    if (journal.environment != 'staging') {
      throw StateError('Captura deshabilitada');
    }
    final caps = await gateway.getCapabilities();
    check();
    if ((mode == 'enroll_card'
            ? !caps.canEnrollSavedCards
            : !caps.canPayWithNativeCard) ||
        caps.isThreeDsAvailable ||
        (cardId != null && !caps.canEnrollSavedCards)) {
      throw StateError('Método no disponible');
    }
    SavedCard? card;
    if (cardId != null) {
      card =
          (await gateway.listSavedCards()).singleWhere((c) => c.id == cardId);
      check();
      if (!_validCard(card) ||
          !FinancialRecoveryJournal.validId(cardId) ||
          card.sdkCardId.isEmpty ||
          !caps.supportedBrands.contains(card.brand.wireId)) {
        throw StateError('Tarjeta no válida');
      }
    }
    final result = await bridge.launchSecureCardCapture(
      publicKey: caps.publicKey!,
      mode: mode,
      amountLabel: amount,
      sdkCardId: card?.sdkCardId ?? '',
      lastFour: card?.lastFour ?? '',
    );
    check();
    if (result == null) return null;
    final latest = await gateway.getCapabilities();
    check();
    if (latest != caps) {
      throw StateError('Las capacidades cambiaron durante la captura');
    }
    final brand = result['brand'] ?? '';
    final token = result['token'] ?? '';
    if (result['mode'] != mode ||
        !{'visa', 'master'}.contains(brand) ||
        (caps.supportedBrands.isNotEmpty &&
            !caps.supportedBrands.contains(brand)) ||
        (mode != 'enroll_card' && caps.supportedBrands.isEmpty) ||
        (card != null && card.brand.wireId != brand) ||
        !RegExp(r'^[a-zA-Z0-9]{16,256}$').hasMatch(token) ||
        !RegExp('[a-zA-Z]').hasMatch(token)) {
      throw StateError('Datos no verificables');
    }
    return (
      token: token,
      brand: brand,
      type: CardPaymentType.values
          .singleWhere((t) => t.wireValue == result['type'])
    );
  }

  Future<SavedCard?> enroll({required bool consent}) =>
      _exclusive(null, () async {
        if (!consent) throw StateError('Se requiere consentimiento');
        final existing = await _enrollment();
        if (existing != null) return _recoverEnrollment(existing);
        final capture = await _capture('enroll_card');
        if (capture == null) return null;
        final entry = await _record(null);
        SavedCard saved;
        try {
          saved = await gateway.saveTokenizedCard(
            cardToken: capture.token,
            idempotencyKey: entry.idempotencyKey,
          );
        } catch (_) {
          return _recoverEnrollment(entry);
        }
        check();
        if (!_validCard(saved) || saved.brand.wireId != capture.brand) {
          throw StateError('Alta pendiente');
        }
        await journal.closeConfirmed(entry.idempotencyKey);
        return saved;
      });

  bool _validCard(SavedCard card) =>
      FinancialRecoveryJournal.validId(card.id) &&
      card.isUsable &&
      card.sdkCardId.isNotEmpty &&
      RegExp(r'^[0-9]{4}$').hasMatch(card.lastFour) &&
      {CardBrand.visa, CardBrand.mastercard}.contains(card.brand);

  Future<FinancialRecoveryEntry?> _enrollment() async =>
      (await journal.listAll())
          .where(
            (e) =>
                e.operationType == FinancialOperationType.cardEnrollment &&
                e.status != RecoveryEntryStatus.resolved,
          )
          .firstOrNull;

  Future<SavedCard?> _recoverEnrollment(FinancialRecoveryEntry e) async {
    check();
    final r =
        await gateway.recoverCardEnrollment(idempotencyKey: e.idempotencyKey);
    check();
    if ((r.isConfirmed && _validCard(r.card!)) ||
        (r.actionRaw == 'FINALIZAR' &&
            r.status == 'ELIMINADA' &&
            r.card == null)) {
      await journal.closeConfirmed(e.idempotencyKey);
      return r.card;
    }
    throw StateError('Alta pendiente de conciliación');
  }

  Future<void> restore() async {
    for (final e in await journal.listAll()) {
      if (e.status == RecoveryEntryStatus.resolved) continue;
      check();
      try {
        if (e.orderId == null) {
          await _exclusive(null, () async {
            final pending = await _enrollment();
            if (pending != null) await _recoverEnrollment(pending);
          });
        } else {
          await pay(order: e.orderId!, amount: null, confirmed: false);
        }
      } catch (_) {
        continue;
      }
    }
  }

  Future<PaymentOutcome> pay({
    required int order,
    required String? amount,
    required bool confirmed,
    String? cardId,
    bool retry = false,
  }) =>
      _exclusive(order, () async {
        if (order <= 0 ||
            (confirmed &&
                (amount == null || (double.tryParse(amount) ?? 0) <= 0))) {
          throw const FormatException('Pedido o importe inválido');
        }
        final existing = await journal.findPendingForOrder(order);
        if (existing != null) {
          final outcome = await _recover(existing, amount);
          if (outcome != PaymentOutcome.retry || !confirmed || !retry) {
            return outcome;
          }
        }
        if (!confirmed || amount == null) return PaymentOutcome.ready;
        final profile = await gateway.getFinancialContext();
        check();
        if (!profile.isValid) {
          throw const FormatException('Contexto financiero inválido');
        }
        final capture = await _capture(
          cardId == null ? 'new_card_payment' : 'saved_card_cvv',
          cardId: cardId,
          amount: '$amount MXN',
        );
        if (capture == null) return PaymentOutcome.cancelled;
        final entry = await _record(
          order,
          context: profile.contexto,
          replaces: existing?.idempotencyKey,
        );
        NativePaymentResponse? response;
        try {
          response = await gateway.payWithCard(
            orderId: order,
            cardToken: capture.token,
            financialContext: entry.financialContext!,
            brandWireId: capture.brand,
            type: capture.type,
            idempotencyKey: entry.idempotencyKey,
            savedCardId: cardId,
          );
        } catch (_) {
          check();
          await journal.updateStatus(
            entry.idempotencyKey,
            status: RecoveryEntryStatus.uncertain,
          );
        }
        check();
        if (response != null) {
          await journal.updateStatus(
            entry.idempotencyKey,
            status: RecoveryEntryStatus.pending,
            paymentId: response.paymentId,
          );
        }
        return _recover(entry.copyWith(paymentId: response?.paymentId), amount);
      });

  Future<PaymentOutcome> _recover(
    FinancialRecoveryEntry e,
    String? amount,
  ) async {
    for (var i = 0; i < 3; i++) {
      check();
      final r = await gateway.recoverNativePayment(
        orderId: e.orderId!,
        idempotencyKey: e.idempotencyKey,
      );
      check();
      if ((r.paymentId ?? 0) <= 0 ||
          (e.paymentId != null && r.paymentId != e.paymentId)) {
        return PaymentOutcome.review;
      }
      e = e.copyWith(paymentId: r.paymentId);
      await journal.updateStatus(
        e.idempotencyKey,
        status: RecoveryEntryStatus.revision,
        paymentId: r.paymentId,
      );
      if (r.action == NativePaymentAction.consultar &&
          !r.isUncertainOperation &&
          i < 2) {
        await Future<void>.delayed(Duration(seconds: 2 + i * 2));
        continue;
      }
      if (r.amount != amount || r.currency != 'MXN' || r.isUncertainOperation) {
        return PaymentOutcome.review;
      }
      if (r.isCommerciallyConfirmed) {
        // Conservar la referencia terminal hasta confirmar la actualización local.
        return PaymentOutcome.approved;
      }
      if (r.actionRaw == 'FINALIZAR' &&
          r.canRetry &&
          r.orderStatus == 'PENDIENTE' &&
          r.reservationStatus == 'ACTIVA' &&
          r.attemptStatus == r.status &&
          {'RECHAZADO', 'CANCELADO'}.contains(r.status)) {
        return PaymentOutcome.retry;
      }
      break;
    }
    return PaymentOutcome.review;
  }
}
