import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../shared/providers/core_providers.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/entities/saved_card.dart';
import '../domain/entities/three_ds_challenge.dart';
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

/// Resultado financiero de un pago nativo. Ningún valor distinto de
/// [approved] acredita el pedido. Ningún valor autoriza un cobro sin una
/// acción explícita posterior del usuario.
enum PaymentOutcome {
  ready,
  review,
  approved,
  retry,
  cancelled,

  /// `CHALLENGE_PENDIENTE`: verificación bancaria 3DS pendiente.
  challengePending,

  /// Recuperación 404 con intención completa: puede solicitarse la
  /// resolución REC-01 con la clave y el contexto originales.
  resolutionAvailable,

  /// REC-01 confirmó `CERRADA_SIN_ENVIO` cotejada: solicitar consentimiento
  /// explícito antes de un nuevo intento con un UUID nuevo.
  consentRequired,

  /// El servidor confirmó un estado final sin cargo (rechazado, cancelado o
  /// vencido) y no admite reintento sobre ese pedido. La entrada se cerró:
  /// ya no bloquea compras nuevas.
  closed,
}

/// Resultado del alta de tarjeta (cartera digital).
enum EnrollmentOutcome {
  saved,
  cancelled,

  /// `SIN_ENVIO_TARJETA`: no se registró. Una nueva alta requiere
  /// consentimiento, token y UUID nuevos.
  notSent,

  /// `ELIMINADA`: la intención terminó sin tarjeta.
  deleted,
  resolutionAvailable,
  consentRequired,
}

class EnrollmentResult {
  const EnrollmentResult(this.outcome, [this.card]);
  final EnrollmentOutcome outcome;
  final SavedCard? card;
}

/// Resultado de un intento de presentar el desafío 3DS. [outcome] proviene
/// siempre de una consulta posterior con el UUID original.
class ChallengeAttempt {
  const ChallengeAttempt(this.outcome, {this.rejection, this.view});
  final PaymentOutcome outcome;
  final ThreeDsRejection? rejection;
  final ThreeDsViewOutcome? view;
}

class FinancialCoordinator {
  FinancialCoordinator(this.journal, this.gateway, this.bridge, this.current);
  final FinancialRecoveryJournal journal;
  final PaymentGatewayAdapter gateway;
  final NativePaymentBridge bridge;
  final bool Function() current;
  static final _active = <String>{};
  static final _hex64 = RegExp(r'^[a-f0-9]{64}$');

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

  /// Contexto financiero vigente (`GET /movil/pagos/contexto`). Se obtiene
  /// antes de cada intención y se persiste antes del POST.
  Future<String> _context() async {
    final profile = await gateway.getFinancialContext();
    check();
    if (!profile.isValid) {
      throw const FormatException('Contexto financiero inválido');
    }
    return profile.contexto;
  }

  /// La vista segura 3DS existe en esta compilación y en la plataforma.
  Future<bool> _threeDsReady() async =>
      (await bridge.getNativeCapabilities())['threeDsSupported'] == true;

  Future<
      ({
        String token,
        String brand,
        CardPaymentType type,
        String? saveToken,
      })?> _capture(
    String mode, {
    String? cardId,
    String amount = '',
  }) async {
    check();
    if (!AppConfig.isSandboxEnvironment(journal.environment)) {
      throw StateError('Captura deshabilitada');
    }
    final caps = await gateway.getCapabilities();
    check();
    if ((mode == 'enroll_card'
            ? !caps.canEnrollSavedCards
            : !caps.canPayWithNativeCard) ||
        !caps.hasKnownAdditionalAuthentication ||
        (cardId != null && !caps.canEnrollSavedCards)) {
      throw StateError('Método no disponible');
    }
    // Con 3DS_2_0 un pago puede requerir desafío: solo se cobra si esta
    // compilación puede presentarlo. Con NO_DISPONIBLE el flujo no cambia.
    if (mode != 'enroll_card' &&
        caps.isThreeDsChallengeEnabled &&
        !await _threeDsReady()) {
      throw StateError('Método no disponible');
    }
    check();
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
      // Guardar al pagar solo se ofrece con la capacidad de cartera vigente;
      // la opción llega desmarcada y nunca se activa sin el usuario.
      offerSave: AppConfig.offersSavedCards &&
          mode == 'new_card_payment' &&
          caps.canEnrollSavedCards,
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
    final saveToken = result['saveToken'];
    return (
      token: token,
      brand: brand,
      type: CardPaymentType.values
          .singleWhere((t) => t.wireValue == result['type']),
      saveToken: AppConfig.offersSavedCards &&
              mode == 'new_card_payment' &&
              caps.canEnrollSavedCards &&
              saveToken != null &&
              saveToken != token &&
              RegExp(r'^[a-zA-Z0-9]{16,256}$').hasMatch(saveToken) &&
              RegExp('[a-zA-Z]').hasMatch(saveToken)
          ? saveToken
          : null,
    );
  }

  /// Intención completa para REC-01: contexto original persistido. Una
  /// referencia 3.2.3 sin contexto se aísla y nunca se completa con el perfil
  /// del día.
  bool _resolvable(FinancialRecoveryEntry e) =>
      _hex64.hasMatch(e.financialContext ?? '');

  // ---------------------------------------------------------------------------
  // Alta de tarjetas
  // ---------------------------------------------------------------------------

  /// Registra una tarjeta. Con [replaceClosed] y una intención previa cuyo
  /// cierre REC-01 se verificó, el consentimiento de esta llamada autoriza el
  /// reemplazo atómico por un UUID nuevo.
  Future<EnrollmentResult> enroll({
    required bool consent,
    bool replaceClosed = false,
  }) =>
      _exclusive(null, () async {
        if (!consent) throw StateError('Se requiere consentimiento');
        final existing = await _enrollment();
        String? replaces;
        if (existing != null) {
          final outcome = await _recoverEnrollment(existing);
          if (outcome.outcome != EnrollmentOutcome.resolutionAvailable ||
              !replaceClosed) {
            return outcome;
          }
          final closed = await _resolveEnrollment(existing);
          if (closed.outcome != EnrollmentOutcome.consentRequired) {
            return closed;
          }
          replaces = existing.idempotencyKey;
        }
        final context = await _context();
        if (existing != null &&
            replaces != null &&
            context != existing.financialContext) {
          // Cambio de perfil: nunca sustituir el contexto de una intención.
          throw StateError('Contexto financiero distinto');
        }
        final capture = await _capture('enroll_card');
        if (capture == null) {
          return const EnrollmentResult(EnrollmentOutcome.cancelled);
        }
        final entry = replaces == null
            ? await _record(null, context: context)
            : await journal.replaceAtomicallyAfterConsent(
                previousIdempotencyKey: replaces,
                newIdempotencyKey: const Uuid().v4(),
                financialContext: context,
                explicitUserConsent: consent,
              );
        check();
        SavedCard saved;
        try {
          saved = await gateway.saveTokenizedCard(
            cardToken: capture.token,
            idempotencyKey: entry.idempotencyKey,
            financialContext: context,
          );
        } catch (_) {
          check();
          await journal.updateStatus(
            entry.idempotencyKey,
            status: RecoveryEntryStatus.uncertain,
          );
          return _recoverEnrollment(entry);
        }
        check();
        if (!_validCard(saved) || saved.brand.wireId != capture.brand) {
          throw StateError('Alta pendiente');
        }
        await journal.closeConfirmed(entry.idempotencyKey);
        return EnrollmentResult(EnrollmentOutcome.saved, saved);
      });

  /// REC-01 para altas: verifica el cierre `CERRADA_SIN_ENVIO` de la intención
  /// pendiente sin crear otra. Devuelve [EnrollmentOutcome.consentRequired]
  /// solo si la respuesta coincide con la intención persistida.
  Future<EnrollmentResult> resolveEnrollment() => _exclusive(null, () async {
        final existing = await _enrollment();
        if (existing == null) {
          return const EnrollmentResult(EnrollmentOutcome.cancelled);
        }
        final outcome = await _recoverEnrollment(existing);
        if (outcome.outcome != EnrollmentOutcome.resolutionAvailable) {
          return outcome;
        }
        return _resolveEnrollment(existing);
      });

  Future<EnrollmentResult> _resolveEnrollment(FinancialRecoveryEntry e) async {
    check();
    if (!_resolvable(e)) throw StateError('Alta pendiente de conciliación');
    final FinancialResolutionResponse r;
    try {
      r = await gateway.resolveCardEnrollment(
        idempotencyKey: e.idempotencyKey,
        financialContext: e.financialContext!,
      );
    } on AppException catch (ex) {
      check();
      if (_repeatable(ex)) {
        return const EnrollmentResult(EnrollmentOutcome.resolutionAvailable);
      }
      throw StateError('Alta pendiente de conciliación');
    }
    check();
    if (!r.matchesEnrollment(
      idempotencyKey: e.idempotencyKey,
      financialContext: e.financialContext!,
    )) {
      throw StateError('Alta pendiente de conciliación');
    }
    return const EnrollmentResult(EnrollmentOutcome.consentRequired);
  }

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

  Future<EnrollmentResult> _recoverEnrollment(FinancialRecoveryEntry e) async {
    check();
    final CardEnrollmentRecoveryResponse r;
    try {
      r = await gateway.recoverCardEnrollment(idempotencyKey: e.idempotencyKey);
    } on AppException catch (ex) {
      check();
      // 404 con intención completa: ofrecer resolución. Nunca deducir
      // ausencia de envío a partir de 404 o 409.
      if (ex.statusCode == 404 && _resolvable(e)) {
        return const EnrollmentResult(EnrollmentOutcome.resolutionAvailable);
      }
      throw StateError('Alta pendiente de conciliación');
    }
    check();
    if (r.isConfirmed && _validCard(r.card!)) {
      await journal.closeConfirmed(e.idempotencyKey);
      return EnrollmentResult(EnrollmentOutcome.saved, r.card);
    }
    if (r.isDeleted) {
      await journal.closeConfirmed(e.idempotencyKey);
      return const EnrollmentResult(EnrollmentOutcome.deleted);
    }
    if (r.isNotSent) {
      await journal.closeConfirmed(e.idempotencyKey);
      return const EnrollmentResult(EnrollmentOutcome.notSent);
    }
    throw StateError('Alta pendiente de conciliación');
  }

  /// Fallos transitorios donde el contrato permite repetir la misma consulta
  /// o resolución con la clave original (sin crear una operación nueva).
  bool _repeatable(AppException ex) =>
      ex.statusCode == 429 ||
      ex.statusCode == 503 ||
      ex.type == AppErrorType.network ||
      ex.type == AppErrorType.timeout ||
      ex.type == AppErrorType.ambiguousCommercial ||
      (ex.statusCode ?? 0) >= 500;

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

  // ---------------------------------------------------------------------------
  // Pagos nativos
  // ---------------------------------------------------------------------------

  /// Paga un pedido. Con una intención previa:
  /// - [retry] (rechazo con `puede_reintentar`) reemplaza la clave en revisión.
  /// - [consent] tras [PaymentOutcome.consentRequired] reemplaza atómicamente
  ///   la clave cerrada por REC-01.
  /// En cualquier otro caso solo consulta con la clave original.
  Future<PaymentOutcome> pay({
    required int order,
    required String? amount,
    required bool confirmed,
    String? cardId,
    bool retry = false,
    bool consent = false,
  }) =>
      _exclusive(order, () async {
        if (order <= 0 ||
            (confirmed &&
                (amount == null || (double.tryParse(amount) ?? 0) <= 0))) {
          throw const FormatException('Pedido o importe inválido');
        }
        final existing = await journal.findPendingForOrder(order);
        String? closedKey;
        if (existing != null) {
          final outcome = await _recover(existing, amount);
          if (outcome == PaymentOutcome.resolutionAvailable &&
              confirmed &&
              consent) {
            // Repetir la resolución (idempotente) inmediatamente antes de
            // reemplazar: el cierre debe seguir verificado.
            final closed = await _resolvePayment(existing, order, amount);
            if (closed != PaymentOutcome.consentRequired) return closed;
            closedKey = existing.idempotencyKey;
          } else if (outcome != PaymentOutcome.retry || !confirmed || !retry) {
            return outcome;
          }
        }
        if (!confirmed || amount == null) return PaymentOutcome.ready;
        final context = await _context();
        if (closedKey != null && context != existing!.financialContext) {
          // Cambio de usuario o perfil: aislar y nunca completar con el perfil
          // actual una intención anterior.
          return PaymentOutcome.review;
        }
        final capture = await _capture(
          cardId == null ? 'new_card_payment' : 'saved_card_cvv',
          cardId: cardId,
          amount: '$amount MXN',
        );
        if (capture == null) return PaymentOutcome.cancelled;
        final entry = closedKey != null
            ? await journal.replaceAtomicallyAfterConsent(
                previousIdempotencyKey: closedKey,
                newIdempotencyKey: const Uuid().v4(),
                financialContext: context,
                explicitUserConsent: consent,
              )
            : await _record(
                order,
                context: context,
                replaces: existing?.idempotencyKey,
              );
        check();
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
        if (response != null && response.paymentId > 0) {
          await journal.updateStatus(
            entry.idempotencyKey,
            status: RecoveryEntryStatus.pending,
            paymentId: response.paymentId,
          );
        }
        final outcome = await _recover(
          entry.copyWith(
            paymentId:
                (response?.paymentId ?? 0) > 0 ? response!.paymentId : null,
          ),
          amount,
        );
        final saveToken = capture.saveToken;
        if (outcome == PaymentOutcome.approved && saveToken != null) {
          await _saveAfterPayment(saveToken, capture.brand);
        }
        return outcome;
      });

  /// Alta opcional elegida en el formulario de pago. Solo ocurre después de
  /// un pago aprobado y con su propio UUID, contexto y registro previo. Un
  /// fallo nunca altera el resultado del pago: queda para la recuperación de
  /// altas con la clave original.
  Future<void> _saveAfterPayment(String token, String brand) async {
    try {
      await _exclusive(null, () async {
        if (await _enrollment() != null) return;
        final caps = await gateway.getCapabilities();
        check();
        if (!caps.canEnrollSavedCards) return;
        final context = await _context();
        final entry = await _record(null, context: context);
        try {
          final saved = await gateway.saveTokenizedCard(
            cardToken: token,
            idempotencyKey: entry.idempotencyKey,
            financialContext: context,
          );
          check();
          if (_validCard(saved) && saved.brand.wireId == brand) {
            await journal.closeConfirmed(entry.idempotencyKey);
          }
        } catch (_) {
          check();
          await journal.updateStatus(
            entry.idempotencyKey,
            status: RecoveryEntryStatus.uncertain,
          );
        }
      });
    } catch (_) {
      // El pago ya está aprobado; el alta pendiente se concilia después.
    }
  }

  /// Revalida con el servidor la intención pendiente de un pedido sin cobrar
  /// ni abrir la captura. Un cierre sin cargo libera la referencia local.
  Future<PaymentOutcome> verify({
    required int order,
    required String amount,
  }) =>
      pay(order: order, amount: amount, confirmed: false);

  /// REC-01 para pagos: con recuperación 404 solicita el cierre de la clave
  /// original y coteja la respuesta. Nunca crea un pago.
  Future<PaymentOutcome> resolve({
    required int order,
    required String amount,
  }) =>
      _exclusive(order, () async {
        final existing = await journal.findPendingForOrder(order);
        if (existing == null) return PaymentOutcome.ready;
        final outcome = await _recover(existing, amount);
        if (outcome != PaymentOutcome.resolutionAvailable) return outcome;
        return _resolvePayment(existing, order, amount);
      });

  Future<PaymentOutcome> _resolvePayment(
    FinancialRecoveryEntry e,
    int order,
    String? amount,
  ) async {
    check();
    if (amount == null || !_resolvable(e)) return PaymentOutcome.review;
    final FinancialResolutionResponse r;
    try {
      r = await gateway.resolveNativePayment(
        orderId: order,
        idempotencyKey: e.idempotencyKey,
        financialContext: e.financialContext!,
      );
    } on AppException catch (ex) {
      check();
      // Cierre sin respuesta: repetir solo la resolución con K y su contexto.
      return _repeatable(ex)
          ? PaymentOutcome.resolutionAvailable
          : PaymentOutcome.review;
    }
    check();
    return r.matchesPayment(
      idempotencyKey: e.idempotencyKey,
      financialContext: e.financialContext!,
      orderId: order,
      amount: amount,
    )
        ? PaymentOutcome.consentRequired
        : PaymentOutcome.review;
  }

  Future<PaymentOutcome> _recover(
    FinancialRecoveryEntry e,
    String? amount,
  ) async {
    for (var i = 0; i < 3; i++) {
      check();
      final NativePaymentRecoveryResponse r;
      try {
        r = await gateway.recoverNativePayment(
          orderId: e.orderId!,
          idempotencyKey: e.idempotencyKey,
        );
      } on AppException catch (ex) {
        check();
        if (ex.statusCode == 404) {
          return _resolvable(e)
              ? PaymentOutcome.resolutionAvailable
              : PaymentOutcome.review;
        }
        // 409: otra operación financiera, contexto histórico o revisión.
        if (ex.statusCode == 409) return PaymentOutcome.review;
        rethrow;
      }
      check();
      if (kDebugMode) {
        // Solo estados del servidor; nunca llaves, contexto ni datos de tarjeta.
        debugPrint(
          '[DG-Native] recovery | order=${e.orderId} pago=${r.paymentId} '
          'intento=${r.attemptStatus} estado=${r.status} '
          'pedido=${r.orderStatus} reserva=${r.reservationStatus} '
          'accion=${r.actionRaw} incierta=${r.isUncertainOperation} '
          'reintento=${r.canRetry} importe_ok=${r.amount == amount} '
          'moneda=${r.currency}',
        );
      }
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
      if (r.isChallengePending) {
        if ((amount != null && r.amount != amount) || r.currency != 'MXN') {
          return PaymentOutcome.review;
        }
        return PaymentOutcome.challengePending;
      }
      if (r.action == NativePaymentAction.consultar &&
          !r.isUncertainOperation &&
          i < 2) {
        await Future<void>.delayed(Duration(seconds: 2 + i * 2));
        continue;
      }
      // Estado final sin cargo confirmado por el servidor (evidencia física
      // 2026-12-17, pedido 4: RECHAZADO + FINALIZAR, reserva VENCIDA, sin
      // reintento). Antes caía en `review` para siempre y bloqueaba toda
      // compra nueva. Un resultado incierto o en curso nunca llega aquí.
      if (r.isClosedWithoutCharge) {
        await journal.closeConfirmed(e.idempotencyKey);
        return PaymentOutcome.closed;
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

  // ---------------------------------------------------------------------------
  // Autenticación bancaria 3DS
  // ---------------------------------------------------------------------------

  /// La compilación, el ambiente y el servidor permiten presentar el desafío.
  /// No consulta la Order: [authenticate] vuelve a verificar todo.
  Future<bool> canPresentChallenge(int order) async {
    check();
    if (!AppConfig.isSandboxEnvironment(journal.environment)) return false;
    final entry = await journal.findPendingForOrder(order);
    if (entry == null || (entry.paymentId ?? 0) <= 0) return false;
    final caps = await gateway.getCapabilities();
    check();
    return caps.canPayWithNativeCard &&
        caps.isThreeDsChallengeEnabled &&
        await _threeDsReady();
  }

  /// Presenta el desafío 3DS con el UUID original y después consulta.
  ///
  /// Cerrar, volver, completar o vencer la vista solo inicia una consulta:
  /// la navegación nunca acredita el pago. Un 204 exige releer el estado.
  Future<ChallengeAttempt> authenticate({
    required int order,
    required String? amount,
  }) =>
      _exclusive(order, () async {
        final entry = await journal.findPendingForOrder(order);
        if (entry == null || (entry.paymentId ?? 0) <= 0) {
          return const ChallengeAttempt(PaymentOutcome.review);
        }
        if (!await canPresentChallenge(order)) {
          return ChallengeAttempt(
            await _recover(entry, amount),
            rejection: ThreeDsRejection.unavailable,
          );
        }
        // Al reanudar, recuperar primero la intención: el desafío debe seguir
        // vigente y la reserva ACTIVA.
        final NativePaymentRecoveryResponse r;
        try {
          r = await gateway.recoverNativePayment(
            orderId: order,
            idempotencyKey: entry.idempotencyKey,
          );
        } on AppException {
          check();
          return ChallengeAttempt(await _recover(entry, amount));
        }
        check();
        if (!r.isChallengePending ||
            r.paymentId != entry.paymentId ||
            r.reservationStatus != 'ACTIVA' ||
            (amount != null && r.amount != amount)) {
          return ChallengeAttempt(await _recover(entry, amount));
        }
        final result = await gateway.requestThreeDsChallenge(
          orderId: order,
          paymentId: entry.paymentId!,
          idempotencyKey: entry.idempotencyKey,
        );
        check();
        ThreeDsViewOutcome? view;
        ThreeDsRejection? rejection;
        switch (result) {
          case ThreeDsChallengePage():
            view = await bridge.presentThreeDsChallenge(result);
            check();
          case ThreeDsChallengeRefresh():
            break;
          case ThreeDsChallengeRejected(:final reason):
            rejection = reason;
            if (reason == ThreeDsRejection.unauthorized) {
              throw const AppException(
                type: AppErrorType.unauthorized,
                statusCode: 401,
                message: 'Inicia sesión para continuar la verificación.',
              );
            }
        }
        return ChallengeAttempt(
          await _recover(entry, amount),
          rejection: rejection,
          view: view,
        );
      });
}
