import '../widgets/purchase_success_view.dart';
import '../../../../core/config/app_config.dart';
import '../../data/financial_coordinator.dart';
import '../../domain/entities/three_ds_challenge.dart';
import '../../domain/services/payment_gateway_adapter.dart';
import '../../../../shared/widgets/feedback/staging_environment_banner.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../checkout/presentation/providers/checkout_provider.dart';
import '../../../orders/domain/entities/order_tracking.dart';
import '../../../orders/presentation/providers/orders_provider.dart';
import '../../data/commercial_payment.dart';
import '../payment_visual.dart';

/// Solo la navegación inmediatamente posterior al consentimiento permite iniciar
/// la compra. Restaurar la ruta o volver del navegador únicamente verifica.
class PurchaseScreen extends ConsumerStatefulWidget {
  const PurchaseScreen({
    super.key,
    this.start = false,
    this.attemptId,
    this.orderId,
  });

  final bool start;
  final String? attemptId;
  final int? orderId;

  /// Resultado al volver al checkout cuando el usuario cerró el formulario de
  /// tarjeta sin enviar el pago y el pedido sin pagar quedó cancelado.
  static const abandonedResult = 'purchase-abandoned';

  @override
  ConsumerState<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends ConsumerState<PurchaseScreen>
    with WidgetsBindingObserver {
  static const List<int> _pollBackoffSeconds = [3, 5, 8];

  int? owner;
  bool busy = false, foreground = true, missingAttempt = false, writing = false;

  /// El servidor confirmó en la última consulta un rechazo definitivo sin
  /// cargo y con reintento permitido. Solo decide qué botones mostrar: cada
  /// nuevo pago vuelve a validarlo con el backend antes de abrir la captura.
  bool retryable = false;
  bool cancelling = false;
  bool deferredVerification = false;
  PurchaseReference? purchase;
  HostedAttempt? attempt;
  OrderTracking? latestTracking;
  FinancialState state = FinancialState.unconfirmed;
  String? notice;
  Timer? timer;
  int _autoChecksUsed = 0;

  /// Seguimiento específico del pago nativo (3DS o REC-01). Nunca habilita un
  /// segundo cobro: solo consulta, verifica o presenta el desafío vigente.
  _NativeFollowUp? followUp;
  bool canChallenge = false;

  /// El intento anterior terminó sin cargo y la referencia se liberó.
  bool previousClosed = false;
  ChallengeAttempt? lastChallenge;

  /// Compra iniciada desde el checkout: mientras se procesa, esta página es
  /// transparente y el botón de pago del checkout muestra la animación.
  late bool inline = widget.start;

  /// El usuario cerró el formulario antes de enviar el pago.
  bool abandoned = false;

  bool get current =>
      mounted && owner != null && ref.read(authProvider).profile?.id == owner;

  bool get _hasAutoCheckBudget => _autoChecksUsed < _pollBackoffSeconds.length;

  bool get _isTerminalState =>
      state == FinancialState.approved ||
      state == FinancialState.rejected ||
      state == FinancialState.cancelled ||
      state == FinancialState.expired;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    owner = ref.read(authProvider).profile?.id;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => run(allowWrite: widget.start));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState next) {
    foreground = next == AppLifecycleState.resumed;
    if (!foreground) {
      timer?.cancel();
      return;
    }
    PaymentDiagnostics.logEvent(
      'app_resumed',
      orderId: purchase?.order ?? widget.orderId,
      paymentId: purchase?.payment,
    );
    if (_isTerminalState) return;
    if (busy) {
      if (_hasAutoCheckBudget) {
        deferredVerification = true;
      }
      return;
    }
    if (_hasAutoCheckBudget) {
      _autoChecksUsed++;
      unawaited(run());
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _openAttempt(HostedAttempt target) async {
    final launch = await target.open();
    PaymentDiagnostics.logEvent(
      'checkout_pro_launch',
      orderId: purchase?.order,
      paymentId: target.id,
      hasCheckoutUrl: target.url != null,
      checkoutHost: target.url?.host,
      launchMode: launch.mode,
      launched: launch.launched,
      errorCode: launch.errorCode,
    );
    if (!mounted || !current) return;
    if (!launch.launched) {
      state = FinancialState.launchFailed;
      notice = launch.errorMessage ??
          'No pudimos abrir Mercado Pago. Intenta nuevamente o verifica tu navegador.';
    }
  }

  Future<void> run({
    bool allowWrite = false,
    bool manual = false,
    bool consent = false,
    bool retry = false,
  }) async {
    if (!current || busy || cancelling) return;
    timer?.cancel();
    setState(() {
      busy = true;
      writing = allowWrite;
      notice = null;
      attempt = null;
      missingAttempt = false;
      followUp = null;
      canChallenge = false;
      previousClosed = false;
      retryable = false;
      state = FinancialState.checking;
    });
    final journal = ref.read(purchaseJournalProvider(owner!));
    final checkout = ref.read(checkoutRepositoryProvider);
    final orders = ref.read(ordersRepositoryProvider);
    try {
      var op = await journal.read(
        attemptId: purchase?.attemptId ?? widget.attemptId,
        orderId: purchase?.order ?? widget.orderId,
      );
      if (!mounted || !current) return;
      if (op == null) {
        context.go(AppRoutes.orders);
        return;
      }
      purchase = op;
      if (op.order == null) {
        if (!allowWrite) {
          state = FinancialState.unconfirmed;
          notice =
              'Continúa la confirmación con la misma referencia de compra.';
          return;
        }
        int order;
        try {
          order = await checkout.confirmCheckout(
            quotationId: op.quote,
            idempotencyKey: op.key,
          );
        } on AppException catch (e) {
          PaymentDiagnostics.logEvent(
            'checkout_confirm_error',
            httpStatus: e.statusCode,
            errorCode: e.type.name,
          );
          if (mounted &&
              current &&
              (e.type == AppErrorType.quoteExpired ||
                  e.type == AppErrorType.validation ||
                  (e.type == AppErrorType.conflict &&
                      {
                        'Mercado Pago deshabilitado',
                        'Método no disponible',
                        'El precio cambió',
                      }.contains(e.message)) ||
                  e.type == AppErrorType.notFound)) {
            await journal.remove(attemptId: op.attemptId);
            if (mounted && current) {
              context.go(AppRoutes.checkout);
            }
            return;
          }
          rethrow;
        }
        op = op.withIds(order: order);
        await journal.save(op);
        if (!mounted || !current) return;
        purchase = op;
      }
      final id = op.order!;
      final tracking = await orders.getOrderTracking(id);
      if (!mounted || !current) return;
      latestTracking = tracking;
      if (tracking.orderId != id || tracking.paymentMethod != op.method) {
        state = FinancialState.unconfirmed;
        notice = 'No se pudo verificar la relación entre pedido y pago.';
        return;
      }
      if (op.native) {
        if (op.method != 'MERCADO_PAGO' ||
            (op.effectiveMode == PurchaseMode.savedCard) !=
                (op.cardId != null)) {
          throw const FormatException();
        }
        final coordinator = ref.read(financialCoordinatorProvider);
        if (op.payment != null &&
            await coordinator.journal.findPendingForOrder(id) == null) {
          await journal.remove(attemptId: op.attemptId);
          if (mounted && current) context.go(AppRoutes.orderDetail(id));
          return;
        }
        final outcome = await coordinator.pay(
          order: id,
          amount: tracking.total.toApiDecimal(),
          cardId: op.cardId,
          confirmed: allowWrite &&
              {'PENDIENTE', 'RECIBIDO'}.contains(tracking.status) &&
              (tracking.paymentStatus == 'SIN_PAGO' || retry || consent),
          retry: retry,
          consent: consent,
        );
        PaymentDiagnostics.logEvent(
          'native_outcome',
          orderId: id,
          financialStatus: outcome.name,
          launchMode: allowWrite ? 'write' : 'check',
        );
        if (!current) return;
        if (outcome == PaymentOutcome.cancelled &&
            allowWrite &&
            await _releaseAbandoned(op, tracking, coordinator)) {
          return;
        }
        if (!current) return;
        ref.invalidate(activeOrdersProvider);
        ref.invalidate(orderTrackingProvider(id));
        if (outcome == PaymentOutcome.approved) {
          final entry = await coordinator.journal.findPendingForOrder(id);
          if (!current || entry == null) return;
          if (op.cart.isNotEmpty &&
              jsonEncode(ref.read(cartProvider).toQuotePayload()) == op.cart) {
            await ref.read(cartProvider.notifier).clear();
          }
          if (!current) return;
          await journal.save(op.withIds(payment: entry.paymentId, cart: ''));
          await coordinator.journal.closeConfirmed(entry.idempotencyKey);
          await journal.remove(attemptId: op.attemptId);
          state = FinancialState.approved;
        } else if (outcome == PaymentOutcome.closed) {
          // El intento anterior terminó sin cargo: se libera la referencia
          // para que la siguiente compra abra el formulario de tarjeta.
          await journal.remove(attemptId: op.attemptId, orderId: id);
          if (!current) return;
          state = FinancialState.rejected;
          previousClosed = true;
          notice =
              'Tu pago anterior no se completó y no se realizó ningún cargo. Ya puedes hacer tu compra de nuevo.';
        } else if (outcome == PaymentOutcome.retry) {
          // Rechazo definitivo verificado por el servidor: sin cargo, mismo
          // pedido y reserva activa. No es una operación incierta.
          state = FinancialState.rejected;
          retryable = true;
          notice = 'No se realizó ningún cargo. Puedes intentarlo nuevamente.';
        } else {
          state = FinancialState.unconfirmed;
          missingAttempt = outcome == PaymentOutcome.cancelled ||
              outcome == PaymentOutcome.ready &&
                  tracking.paymentStatus == 'SIN_PAGO';
          final challenge = lastChallenge;
          lastChallenge = null;
          if (outcome == PaymentOutcome.challengePending) {
            state = FinancialState.pending;
            followUp = _NativeFollowUp.challenge;
            try {
              canChallenge = await coordinator.canPresentChallenge(id);
            } catch (_) {
              canChallenge = false;
            }
            if (!current) return;
          } else if (outcome == PaymentOutcome.resolutionAvailable) {
            followUp = _NativeFollowUp.resolution;
          }
          notice = switch (outcome) {
            PaymentOutcome.cancelled =>
              'Cerraste el formulario de tarjeta. No se envió el pago ni se realizó ningún cargo.',
            PaymentOutcome.ready =>
              'Verifica el pedido antes de continuar al pago.',
            PaymentOutcome.challengePending =>
              _challengeNotice(challenge, canChallenge),
            PaymentOutcome.resolutionAvailable =>
              'No encontramos el registro de tu último intento en el servidor. Verifícalo antes de continuar: así evitamos cualquier cobro duplicado.',
            PaymentOutcome.consentRequired =>
              'La operación anterior se cerró sin enviarse. Confirma si deseas iniciar un nuevo intento.',
            _ =>
              'Estamos verificando el estado de tu pago. No necesitas realizar otro pago mientras confirmamos la operación.'
          };
        }
        return;
      }
      if (op.method != 'MERCADO_PAGO' &&
          op.cart.isNotEmpty &&
          jsonEncode(ref.read(cartProvider).toQuotePayload()) == op.cart) {
        await ref.read(cartProvider.notifier).clear();
        if (!mounted || !current) return;
        op = op.withIds(order: id, cart: '');
        await journal.save(op);
        if (!mounted || !current) return;
      }
      ref.invalidate(activeOrdersProvider);
      ref.invalidate(orderTrackingProvider(id));
      if (op.method != 'MERCADO_PAGO') {
        await journal.remove(attemptId: op.attemptId);
        if (!mounted || !current) return;
        if (op.method == 'SPEI' && tracking.needsSpeiReference) {
          context.go(
            AppRoutes.speiPayment(id),
            extra: tracking.total.toApiDecimal(),
          );
        } else if (tracking.status == 'CANCELADO' ||
            !{'SIN_PAGO', 'PENDIENTE'}.contains(tracking.paymentStatus)) {
          context.go(AppRoutes.orderDetail(id));
        } else {
          context.go(
            AppRoutes.orderConfirmation(id),
            extra: {
              'paymentMethod': op.method,
              'total': tracking.total.toApiDecimal(),
              'modality': tracking.modality,
            },
          );
        }
        return;
      }

      if (op.effectiveMode != PurchaseMode.checkoutPro) {
        throw const FormatException();
      }
      HostedAttempt result;
      try {
        result = await checkout.checkoutPro(id, payment: op.payment);
        PaymentDiagnostics.logEvent(
          'checkout_pro_get',
          orderId: id,
          paymentId: result.id,
          httpStatus: 200,
          hasCheckoutUrl: result.url != null,
          checkoutHost: result.url?.host,
          financialStatus: result.status,
          checkoutStatus: result.checkoutStatus,
        );
      } on AppException catch (e) {
        PaymentDiagnostics.logEvent(
          'checkout_pro_get_error',
          orderId: id,
          paymentId: op.payment,
          httpStatus: e.statusCode,
          errorCode: e.type.name,
        );
        if (e.type != AppErrorType.notFound || op.payment != null) rethrow;
        if (!mounted || !current) return;
        if (tracking.status == 'CANCELADO') {
          state = FinancialState.cancelled;
          return;
        }
        if (!tracking.canCustomerCancel ||
            tracking.paymentStatus != 'SIN_PAGO') {
          state = FinancialState.unconfirmed;
          notice = 'Consulta el estado actualizado del pedido.';
          return;
        }
        if (!allowWrite) {
          missingAttempt = true;
          state = FinancialState.pending;
          notice = 'El pedido está registrado. Puedes continuar al pago.';
          return;
        }
        final caps =
            await ref.read(paymentGatewayAdapterProvider).getCapabilities();
        if (!current || !caps.checkoutProAvailable) return;
        result = await checkout.checkoutPro(id, creationKey: op.payKey);
        PaymentDiagnostics.logEvent(
          'checkout_pro_post',
          orderId: id,
          paymentId: result.id,
          httpStatus: 200,
          hasCheckoutUrl: result.url != null,
          checkoutHost: result.url?.host,
          financialStatus: result.status,
          checkoutStatus: result.checkoutStatus,
        );
      }
      if (!mounted || !current) return;
      await journal.save(op.withIds(payment: result.id));
      if (!mounted || !current) return;
      final payableOrder = tracking.canCustomerCancel &&
          {'SIN_PAGO', 'PENDIENTE'}.contains(tracking.paymentStatus);
      attempt = payableOrder ? result : null;
      state = result.state;
      if (result.status == 'APROBADO' && state == FinancialState.unconfirmed) {
        notice = 'Estamos conciliando el pago con tu pedido.';
      }

      final officialAction = result.checkoutAction;
      if (officialAction == CheckoutAction.reservaVencida) {
        state = FinancialState.expired;
        notice =
            'La reserva de inventario venció antes de acreditarse el pago. Revisa tu pedido o crea uno nuevo.';
      } else if (officialAction == CheckoutAction.revision) {
        state = FinancialState.unconfirmed;
        notice =
            'Tu pago requiere revisión y conciliación. Conservamos tu referencia sin generar cobros duplicados.';
      } else if (officialAction == CheckoutAction.recuperarCheckout &&
          !allowWrite) {
        notice =
            'Tienes un enlace activo de Mercado Pago para este pedido. Puedes abrirlo para completar tu pago.';
      }

      // Nunca mostrar éxito verde si el pedido y el pago aún no concilian en APROBADO.
      if (state != FinancialState.pending &&
          state != FinancialState.unconfirmed &&
          officialAction != CheckoutAction.reservaVencida &&
          tracking.paymentStatus != result.status) {
        state = FinancialState.pending;
        notice = 'Estamos conciliando el pago con tu pedido.';
      }

      if (state == FinancialState.approved &&
          op.cart.isNotEmpty &&
          jsonEncode(ref.read(cartProvider).toQuotePayload()) == op.cart) {
        await ref.read(cartProvider.notifier).clear();
        if (!current) return;
        await journal.save(op.withIds(payment: result.id, cart: ''));
      }
      if (allowWrite && payableOrder && foreground) {
        if (result.canOpen) {
          await _openAttempt(result);
        } else if (state == FinancialState.pending ||
            state == FinancialState.unconfirmed) {
          // Si el backend devolvió un intento pendiente sin URL válida, informarlo
          // explícitamente en lugar de caer silenciosamente en verificación infinita.
          state = FinancialState.launchFailed;
          notice = result.rawUrlProvided
              ? 'El enlace devuelto por Mercado Pago no pudo validarse con seguridad.'
              : 'Mercado Pago aún está preparando el enlace de pago. Intenta consultar en unos segundos.';
          PaymentDiagnostics.logEvent(
            'checkout_pro_url_missing',
            orderId: id,
            paymentId: result.id,
            hasCheckoutUrl: false,
            financialStatus: result.status,
            checkoutStatus: result.checkoutStatus,
          );
        }
      } else if (!allowWrite &&
          !manual &&
          (state == FinancialState.pending ||
              state == FinancialState.unconfirmed) &&
          _hasAutoCheckBudget &&
          foreground) {
        final delaySeconds = _pollBackoffSeconds[_autoChecksUsed];
        timer = Timer(Duration(seconds: delaySeconds), () {
          if (!mounted || !current || !foreground || !_hasAutoCheckBudget) {
            return;
          }
          _autoChecksUsed++;
          unawaited(run());
        });
      }
    } on AppException catch (e) {
      PaymentDiagnostics.logEvent(
        'checkout_pro_exception',
        orderId: purchase?.order,
        paymentId: purchase?.payment,
        httpStatus: e.statusCode,
        errorCode: e.type.name,
      );
      state = FinancialState.unconfirmed;
      notice = switch (e.type) {
        AppErrorType.serviceUnavailable =>
          'El servicio de pago está temporalmente indisponible o en conciliación.',
        AppErrorType.unauthorized => 'Inicia sesión para recuperar tu compra.',
        AppErrorType.rateLimited =>
          'Espera unos minutos antes de volver a consultar.',
        AppErrorType.timeout =>
          'El servidor está tardando más de lo habitual en responder (arranque en frío). Tu pago no fue rechazado; conservamos tu referencia para consultar sin duplicar cobros.',
        AppErrorType.network ||
        AppErrorType.ambiguousCommercial =>
          'No pudimos confirmar la conexión con el servidor. Tu pago no fue rechazado; conservamos tu referencia e idempotencia para consultar de nuevo.',
        _ =>
          'No se pudo verificar la compra. Revisa el pedido o vuelve a consultar.',
      };
    } on CardCaptureUnavailableException {
      // El formulario no llegó a abrirse o se cerró sin acción del usuario
      // (p. ej. recreación de la Activity). La captura precede a cualquier
      // intento registrado, así que no hubo pago.
      PaymentDiagnostics.logEvent(
        'native_flow_error',
        orderId: purchase?.order,
        errorCode: 'capture_unavailable',
      );
      final op = purchase;
      final tracking = latestTracking;
      if (inline &&
          op != null &&
          op.order != null &&
          tracking != null &&
          tracking.orderId == op.order &&
          await _releaseAbandoned(
            op,
            tracking,
            ref.read(financialCoordinatorProvider),
          )) {
        return;
      }
      state = FinancialState.unconfirmed;
      missingAttempt = true;
      notice =
          'No pudimos abrir el formulario seguro de tarjeta. No se realizó ningún cargo; vuelve a intentarlo.';
    } catch (e) {
      // Solo el tipo y los mensajes internos de StateError (sin datos de
      // tarjeta ni tokens), y solo en compilaciones de depuración.
      PaymentDiagnostics.logEvent(
        'native_flow_error',
        orderId: purchase?.order,
        errorCode: e is StateError ? e.message : e.runtimeType.toString(),
      );
      state = FinancialState.unconfirmed;
      notice = purchase?.native == true
          ? 'No se pudo confirmar la operación. Consulta el estado antes de volver a pagar.'
          : 'No se pudo continuar. Vuelve a consultar tu compra.';
    } finally {
      if (mounted && current && abandoned) {
        busy = false;
        if (context.canPop()) {
          context.pop(PurchaseScreen.abandonedResult);
        } else {
          context.go(AppRoutes.checkout);
        }
      } else if (current) {
        setState(() {
          busy = false;
          writing = false;
          inline = false;
          if (state == FinancialState.checking) {
            state = FinancialState.unconfirmed;
          }
        });
        if (deferredVerification &&
            foreground &&
            !_isTerminalState &&
            _hasAutoCheckBudget) {
          deferredVerification = false;
          _autoChecksUsed++;
          unawaited(run());
        } else {
          deferredVerification = false;
        }
      }
    }
  }

  /// Formulario cerrado antes de enviar el pago: no existe intento de cobro
  /// (la captura precede al registro y al POST). Si el pedido sigue sin pago,
  /// se cancela con el contrato existente para liberar la reserva y el
  /// usuario vuelve al checkout con su carrito. El pedido cancelado se
  /// conserva en el historial del servidor. Ante cualquier duda (intento
  /// registrado, pago distinto de SIN_PAGO o fallo al cancelar) no se toca
  /// nada y se muestra el estado para consultarlo.
  Future<bool> _releaseAbandoned(
    PurchaseReference op,
    OrderTracking tracking,
    FinancialCoordinator coordinator,
  ) async {
    final id = op.order!;
    if (tracking.paymentStatus != 'SIN_PAGO' ||
        !tracking.canCustomerCancel ||
        await coordinator.journal.findPendingForOrder(id) != null) {
      return false;
    }
    if (!current) return false;
    try {
      await ref.read(ordersRepositoryProvider).cancelOrder(id);
    } catch (_) {
      return false;
    }
    if (!current) return false;
    await ref
        .read(purchaseJournalProvider(owner!))
        .remove(attemptId: op.attemptId, orderId: id);
    ref.invalidate(activeOrdersProvider);
    ref.invalidate(orderTrackingProvider(id));
    PaymentDiagnostics.logEvent(
      'native_form_abandoned',
      orderId: id,
      financialStatus: 'order_cancelled',
    );
    abandoned = true;
    return true;
  }

  String _challengeNotice(ChallengeAttempt? previous, bool available) {
    if (previous?.view == ThreeDsViewOutcome.expired) {
      return 'La ventana de verificación bancaria se cerró por tiempo. Tu pago no fue rechazado por eso; seguimos consultando su estado.';
    }
    if (previous?.rejection == ThreeDsRejection.rateLimited) {
      return 'Espera unos momentos antes de volver a abrir la verificación bancaria.';
    }
    if (previous != null) {
      return 'Consultamos tu pago después de la verificación bancaria. Si tu banco aún no responde, vuelve a consultar en unos momentos.';
    }
    return available
        ? 'Tu banco solicitó una verificación adicional. Complétala para continuar; no necesitas realizar otro pago.'
        : 'Tu banco solicitó una verificación adicional que aún no está disponible en esta app. Tu pago no fue rechazado; consulta su estado o revisa tu pedido.';
  }

  /// Presenta el desafío 3DS vigente y después vuelve a consultar con la
  /// clave original. La vista nunca confirma el pago por sí misma.
  Future<void> completeVerification() async {
    final id = purchase?.order;
    if (!current || busy || id == null) return;
    timer?.cancel();
    setState(() {
      busy = true;
      writing = false;
      notice = null;
      state = FinancialState.checking;
    });
    var refresh = true;
    try {
      lastChallenge = await ref.read(financialCoordinatorProvider).authenticate(
            order: id,
            amount: latestTracking?.total.toApiDecimal(),
          );
    } on AppException catch (e) {
      lastChallenge = null;
      if (e.type == AppErrorType.unauthorized) {
        refresh = false;
        state = FinancialState.unconfirmed;
        notice = 'Inicia sesión de nuevo para continuar la verificación.';
      }
    } catch (_) {
      lastChallenge = null;
    } finally {
      if (current) {
        setState(() {
          busy = false;
          if (state == FinancialState.checking) {
            state = FinancialState.unconfirmed;
          }
        });
      }
    }
    if (refresh && current) await run(manual: true);
  }

  /// REC-01: verifica el cierre de la clave original y solo con
  /// consentimiento explícito inicia un intento nuevo.
  Future<void> verifyPreviousAttempt() async {
    final id = purchase?.order;
    final amount = latestTracking?.total.toApiDecimal();
    if (!current || busy || id == null || amount == null) return;
    timer?.cancel();
    setState(() {
      busy = true;
      writing = false;
      notice = null;
      state = FinancialState.checking;
    });
    PaymentOutcome? outcome;
    try {
      outcome = await ref
          .read(financialCoordinatorProvider)
          .resolve(order: id, amount: amount);
    } catch (_) {
      outcome = null;
    } finally {
      if (current) {
        setState(() {
          busy = false;
          if (state == FinancialState.checking) {
            state = FinancialState.unconfirmed;
          }
        });
      }
    }
    if (!current || !mounted) return;
    if (outcome != PaymentOutcome.consentRequired) {
      await run(manual: true);
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Intento anterior cerrado'),
        content: Text(
          'Confirmamos que el intento anterior se cerró sin enviarse a Mercado Pago y no generó ningún cargo. '
          '¿Deseas pagar ${latestTracking?.total.format(includeCurrencyCode: true) ?? 'este pedido'} con una nueva captura de tu tarjeta?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sí, pagar de nuevo'),
          ),
        ],
      ),
    );
    if (!current || !mounted) return;
    if (accepted == true) {
      await run(allowWrite: true, consent: true);
    } else {
      setState(() {
        state = FinancialState.unconfirmed;
        followUp = _NativeFollowUp.resolution;
        notice =
            'No se realizó ningún cargo. Puedes iniciar el pago cuando lo decidas.';
      });
    }
  }

  /// Cancela el pedido en el servidor. No borra registros financieros: la
  /// consulta posterior cierra la referencia solo si el servidor confirma
  /// que el intento terminó sin cargo.
  Future<void> cancelPurchase() async {
    final id = purchase?.order;
    if (!current || id == null || busy || cancelling) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar compra'),
        content: const Text(
          'No se realizó ningún cargo. Si cancelas, liberaremos los productos reservados para este pedido.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (accepted != true || !current || busy || cancelling) return;
    setState(() => cancelling = true);
    String? error;
    try {
      await ref.read(ordersRepositoryProvider).cancelOrder(id);
    } on AppException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No pudimos cancelar el pedido. Inténtalo de nuevo.';
    }
    if (!mounted) return;
    setState(() => cancelling = false);
    ref.invalidate(activeOrdersProvider);
    ref.invalidate(orderTrackingProvider(id));
    if (!current) return;
    await run(manual: true);
    if (error != null && mounted && current) {
      setState(() => notice = error);
    }
  }

  Future<void> viewOrder() async {
    final id = purchase?.order;
    if (!current || id == null || busy) return;
    timer?.cancel();
    if (state != FinancialState.pending &&
        state != FinancialState.unconfirmed &&
        state != FinancialState.launchFailed &&
        state != FinancialState.checking) {
      await ref
          .read(purchaseJournalProvider(owner!))
          .remove(attemptId: purchase?.attemptId, orderId: id);
    }
    if (mounted && current) context.go(AppRoutes.orderDetail(id));
  }

  @override
  Widget build(BuildContext context) {
    if (inline || abandoned) {
      // Sin pantalla intermedia: el checkout sigue visible con su botón
      // animado. Se bloquean toques y el gesto atrás mientras se procesa.
      return const PopScope(
        canPop: false,
        child: AbsorbPointer(child: SizedBox.expand()),
      );
    }
    final isApproved = state == FinancialState.approved;
    final cs = Theme.of(context).colorScheme;

    final title = switch (state) {
      FinancialState.checking =>
        writing ? 'Preparando tu pago' : 'Verificando el pago',
      FinancialState.approved => '¡Pago exitoso!',
      FinancialState.rejected => 'Pago rechazado',
      FinancialState.cancelled => 'Pago cancelado',
      FinancialState.expired => 'El pago ha vencido',
      FinancialState.launchFailed => 'No pudimos abrir Mercado Pago',
      FinancialState.pending => followUp == _NativeFollowUp.challenge
          ? 'Verificación bancaria pendiente'
          : purchase?.order == null
              ? 'Confirmación pendiente'
              : 'Pago pendiente',
      FinancialState.unconfirmed => followUp == _NativeFollowUp.resolution
          ? 'Operación por verificar'
          : purchase?.order == null
              ? 'Confirmación pendiente'
              : 'Pago sin confirmar',
    };

    final message = notice ??
        switch (state) {
          FinancialState.approved =>
            'Tu pago quedó confirmado por DulceGestión.',
          FinancialState.rejected =>
            'Mercado Pago rechazó el cobro. Puedes revisar tu pedido o intentar con otro método.',
          FinancialState.cancelled =>
            'Este intento de pago fue cancelado. El pedido conserva su estado actual.',
          FinancialState.expired =>
            'La vigencia de este enlace de pago terminó antes de completarse.',
          FinancialState.launchFailed =>
            'No fue posible abrir la ventana de Mercado Pago en este dispositivo.',
          FinancialState.pending =>
            'Tu pago sigue en proceso de acreditación. Puedes consultar de nuevo en unos momentos.',
          FinancialState.unconfirmed =>
            'Todavía no pudimos confirmar el estado de tu pago.',
          FinancialState.checking => writing
              ? 'Conectando de forma segura con Mercado Pago.'
              : 'Consultando tu compra en DulceGestión.',
        };

    final amountLabel = latestTracking?.total.format(includeCurrencyCode: true);
    final orderReference = latestTracking?.folio;

    final actions = <Widget>[
      if (AppConfig.usesSandboxBackend)
        const StagingEnvironmentBanner(isFinancialFlow: true, compact: true),
    ];
    if (busy && writing) {
      actions.add(
        Semantics(
          label: 'Preparando tu pago',
          child: SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                disabledBackgroundColor: cs.primary,
              ),
              onPressed: null,
              child: const PaymentDots(),
            ),
          ),
        ),
      );
    } else if (!busy) {
      if (isApproved) {
        if (purchase?.order != null) {
          actions.add(
            FilledButton(
              onPressed: viewOrder,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF15803D),
              ),
              child: const Text('Ver mi pedido'),
            ),
          );
        }
        actions.add(
          OutlinedButton(
            onPressed: () => context.go(AppRoutes.home),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.72)),
            ),
            child: const Text('Volver al inicio'),
          ),
        );
      } else {
        // Acción principal jerárquica según el estado
        if (retryable) {
          actions.add(
            FilledButton(
              onPressed: () => run(allowWrite: true, retry: true),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: const Text('Volver a pagar'),
            ),
          );
          actions.add(
            OutlinedButton(
              onPressed: cancelling ? null : cancelPurchase,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
              child: Text(cancelling ? 'Cancelando...' : 'Cancelar compra'),
            ),
          );
        } else if (previousClosed) {
          actions.add(
            FilledButton(
              onPressed: () => context.go(AppRoutes.checkout),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: const Text('Continuar con mi compra'),
            ),
          );
        } else if (followUp == _NativeFollowUp.challenge && canChallenge) {
          actions.add(
            FilledButton(
              onPressed: completeVerification,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: const Text('Completar verificación bancaria'),
            ),
          );
        } else if (followUp == _NativeFollowUp.resolution) {
          actions.add(
            FilledButton(
              onPressed: verifyPreviousAttempt,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: const Text('Verificar intento anterior'),
            ),
          );
        } else if (missingAttempt ||
            (purchase != null && purchase!.order == null)) {
          actions.add(
            FilledButton(
              onPressed: () => run(allowWrite: true),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: const Text('Continuar'),
            ),
          );
          if (purchase?.order != null &&
              latestTracking?.canCustomerCancel == true &&
              latestTracking?.paymentStatus == 'SIN_PAGO') {
            actions.add(
              OutlinedButton(
                onPressed: cancelling ? null : cancelPurchase,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: Text(cancelling ? 'Cancelando...' : 'Cancelar compra'),
              ),
            );
          }
        } else if (attempt?.canOpen == true &&
            (state == FinancialState.pending ||
                state == FinancialState.unconfirmed ||
                state == FinancialState.launchFailed)) {
          actions.add(
            FilledButton(
              onPressed: () => run(allowWrite: true),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: Text(
                state == FinancialState.launchFailed
                    ? 'Intentar abrir Mercado Pago'
                    : 'Abrir Mercado Pago',
              ),
            ),
          );
        }

        if (state == FinancialState.pending ||
            state == FinancialState.unconfirmed ||
            state == FinancialState.launchFailed) {
          final hasPrimaryAbove = actions.isNotEmpty;
          actions.add(
            hasPrimaryAbove
                ? OutlinedButton(
                    onPressed: () => run(manual: true),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: const Text('Volver a consultar'),
                  )
                : FilledButton(
                    onPressed: () => run(manual: true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: const Text('Volver a consultar'),
                  ),
          );
        }

        if (purchase?.order != null) {
          final hasPrimaryAbove = actions.isNotEmpty;
          actions.add(
            hasPrimaryAbove
                ? OutlinedButton(
                    onPressed: viewOrder,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: const Text('Ver mi pedido'),
                  )
                : FilledButton(
                    onPressed: viewOrder,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: const Text('Ver mi pedido'),
                  ),
          );
        }

        actions.add(
          TextButton(
            onPressed: () {
              timer?.cancel();
              context.go(AppRoutes.home);
            },
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
            child: const Text('Volver al inicio'),
          ),
        );
      }
    }

    Widget popScope(Widget child) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            timer?.cancel();
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.orders);
            }
          },
          child: child,
        );

    // Éxito solo con pago APROBADO confirmado por el backend.
    if (isApproved && !busy) {
      return popScope(
        PurchaseSuccessView(
          key: ValueKey('success-${purchase?.order}'),
          orderReference: orderReference,
          total: latestTracking?.total,
          onViewOrder: purchase?.order != null ? viewOrder : null,
          onHome: () => context.go(AppRoutes.home),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        timer?.cancel();
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.orders);
        }
      },
      child: PaymentVisual(
        state: state,
        title: title,
        message: message,
        amountLabel: amountLabel,
        orderReference: orderReference,
        showProgressBar: busy && !writing,
        actions: actions,
      ),
    );
  }
}

/// Seguimiento del pago nativo que no autoriza cobros nuevos por sí mismo.
enum _NativeFollowUp {
  /// `CHALLENGE_PENDIENTE`: verificación bancaria 3DS pendiente.
  challenge,

  /// Recuperación 404: verificar la clave original con REC-01.
  resolution,
}
