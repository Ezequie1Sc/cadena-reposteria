import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../payments/domain/services/payment_gateway_adapter.dart';
import '../../../payments/data/financial_coordinator.dart';
import '../../../../core/config/app_config.dart';
import 'dart:async';
import '../../../addresses/presentation/screens/address_form_screen.dart'
    show addressKindIcon;
import 'dart:convert';

import 'package:flutter/services.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../shared/widgets/commerce/animated_price_text.dart';
import '../../../branches/domain/entities/branch.dart';
import '../../../orders/presentation/widgets/orders_ui.dart';
import '../../../payments/presentation/widgets/animated_card_preview.dart';
import '../widgets/checkout_v5_widgets.dart';
import '../../../payments/presentation/screens/purchase_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../addresses/domain/entities/customer_address.dart';
import '../../../orders/presentation/providers/orders_provider.dart';
import '../../../addresses/presentation/providers/addresses_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../branches/presentation/providers/branches_provider.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../payments/data/commercial_payment.dart';
import '../../../payments/domain/entities/saved_card.dart';
import '../../../payments/presentation/widgets/checkout_payment_selector_sheet.dart';
import '../../domain/entities/quotation.dart';
import '../providers/checkout_provider.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  String _modality = 'RECOGIDA';
  String? _paymentMethod;
  CheckoutCardMode _cardMode = CheckoutCardMode.alternative;
  SavedCard? _selectedSavedCard;
  Map<String, Quotation> _offers = {};
  static const _methods = {
    'MERCADO_PAGO': (
      'Tarjeta de crédito o débito',
      'Pago seguro mediante Mercado Pago',
      LucideIcons.creditCard
    ),
    'SPEI': (
      'Transferencia SPEI',
      'Verificación del abono',
      LucideIcons.landmark
    ),
    'CONTRA_ENTREGA': (
      'Pago al recibir',
      'Paga en efectivo al recibir tu pedido',
      LucideIcons.banknote
    ),
  };
  int? _selectedAddressId;

  Quotation? _quotation;
  int? _deliveryBranch;
  bool _loadingQuote = false;
  bool _confirming = false;
  String? _quoteError;
  bool _routingFallback = false;
  bool _commercialBlock = false;
  bool _retryQuote = false;
  int _quoteRequest = 0;
  int _step = 0;
  bool _forward = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchQuotation());
  }

  Future<void> _fetchQuotation() async {
    if (!mounted) return;
    final request = ++_quoteRequest;
    final cart = ref.read(cartProvider);
    setState(() {
      _quotation = null;
      _offers = {};
      _loadingQuote = false;
      _quoteError = null;
      _routingFallback = false;
      _commercialBlock = false;
      _retryQuote = false;
    });
    if (cart.isEmpty) return;

    final branch = ref.read(activeBranchProvider);
    final addresses =
        ref.read(addressesProvider).valueOrNull ?? const <CustomerAddress>[];
    if (_modality == 'DOMICILIO' &&
        _selectedAddressId == null &&
        addresses.isNotEmpty) {
      final def =
          addresses.where((a) => a.isDefault).firstOrNull ?? addresses.first;
      _selectedAddressId = def.id;
    }

    if (_modality == 'RECOGIDA') {
      if (branch == null) {
        setState(
          () => _quoteError = 'Selecciona una sucursal para recoger tu pedido.',
        );
        return;
      }
    } else if (_selectedAddressId == null) {
      setState(() {
        _quotation = null;
        _quoteError =
            'Registra o selecciona un domicilio para cotizar el envío.';
      });
      return;
    }

    setState(() => _loadingQuote = true);

    try {
      final candidates = [
        'MERCADO_PAGO',
        if (ref.read(transferInstructionsProvider).valid) 'SPEI',
        if (_modality == 'DOMICILIO') 'CONTRA_ENTREGA',
      ];
      final offers = <String, Quotation>{};
      AppException? failure;
      final repo = ref.read(checkoutRepositoryProvider);
      await Future.wait(
        candidates.map((method) async {
          try {
            final q = await repo.requestQuotation(
              modality: _modality,
              paymentMethod: method,
              products: cart.toQuotePayload(),
              branchId: _modality == 'RECOGIDA' ? branch?.id : _deliveryBranch,
              addressId: _modality == 'DOMICILIO' ? _selectedAddressId : null,
            );
            if (q.modality == _modality &&
                q.paymentMethod == method &&
                (_modality != 'DOMICILIO' ||
                    ((_deliveryBranch == null ||
                            _deliveryBranch == q.branchId) &&
                        (q.distanceKm ?? -1) >= 0)) &&
                !q.isExpired) {
              offers[method] = q;
            } else if (q.isExpired) {
              failure = const AppException(
                type: AppErrorType.quoteExpired,
                message:
                    'La cotización venció. Actualiza el importe para continuar.',
              );
            } else {
              failure = const AppException(
                type: AppErrorType.server,
                message: 'Recibimos una cotización distinta de la solicitada.',
              );
            }
          } on AppException catch (e) {
            if (!{'Mercado Pago deshabilitado', 'Método no disponible'}
                .contains(e.message)) {
              failure = e;
            }
          }
        }),
      );
      if (!mounted || request != _quoteRequest) return;
      if (offers.isEmpty && failure != null) throw failure!;
      setState(() {
        _offers = {
          for (final method in candidates)
            if (offers.containsKey(method)) method: offers[method]!,
        };
        _paymentMethod = offers.containsKey(_paymentMethod)
            ? _paymentMethod
            : _offers.keys.firstOrNull;
        _quotation = offers[_paymentMethod];
        if (offers.isEmpty) {
          _commercialBlock = true;
          _quoteError = _modality == 'RECOGIDA'
              ? 'Esta sucursal no tiene un método de pago habilitado para retiro.'
              : 'No hay métodos habilitados para esta entrega.';
        }
      });
    } on AppException catch (e) {
      if (!mounted || request != _quoteRequest) return;
      setState(() {
        _quotation = null;
        _quoteError = e.message;
        _retryQuote = e.isRetryable ||
            {
              AppErrorType.quoteExpired,
              AppErrorType.server,
              AppErrorType.rateLimited,
            }.contains(e.type);
        _routingFallback = e.type == AppErrorType.routingUnavailable;
      });
    } catch (_) {
      if (!mounted || request != _quoteRequest) return;
      setState(() {
        _quotation = null;
        _retryQuote = true;
        _quoteError =
            'No fue posible obtener la cotización. Intenta nuevamente.';
      });
    } finally {
      if (mounted && request == _quoteRequest) {
        setState(() => _loadingQuote = false);
      }
    }
  }

  Future<void> _confirmOrder() async {
    final quotation = _quotation;
    if (_confirming || _loadingQuote || quotation == null) return;
    if (quotation.isExpired) {
      AppToast.warning(
        context,
        'Cotización vencida',
        'Actualizando precios y existencias antes de confirmar.',
      );
      await _fetchQuotation();
      return;
    }

    if (quotation.paymentMethod == 'MERCADO_PAGO' &&
        _cardMode == CheckoutCardMode.alternative) {
      await _selectPayment();
      return;
    }
    setState(() => _confirming = true);
    try {
      final account = ref.read(authProvider).profile?.id;
      if (account == null) {
        context.go(AppRoutes.login);
        return;
      }
      final journal = ref.read(purchaseJournalProvider(account));
      final mode = switch (quotation.paymentMethod) {
        'MERCADO_PAGO' => switch (_cardMode) {
            CheckoutCardMode.newCard => PurchaseMode.newCard,
            CheckoutCardMode.savedCard => PurchaseMode.savedCard,
            CheckoutCardMode.checkoutPro => PurchaseMode.checkoutPro,
            _ => throw StateError('Elige un método'),
          },
        'SPEI' => PurchaseMode.spei,
        'CONTRA_ENTREGA' => PurchaseMode.delivery,
        _ => throw StateError('Método desconocido')
      };
      final cart = jsonEncode(ref.read(cartProvider).toQuotePayload());
      // Una compra nativa anterior ya concluida no debe abrir la pantalla en
      // modo consulta: eso impedía mostrar el formulario de tarjeta nueva.
      final found = await findPreviousPurchase(
        entries: await journal.listAll(),
        quote: quotation.quotationId,
        cart: cart,
        hasPendingPayment: (order) async =>
            await ref
                .read(financialCoordinatorProvider)
                .journal
                .findPendingForOrder(order) !=
            null,
      );
      for (final done in found.stale) {
        await journal.remove(attemptId: done.attemptId);
      }
      final previous = found.reference;
      if (!mounted || ref.read(authProvider).profile?.id != account) return;
      if (previous != null &&
          (previous.effectiveMode != mode ||
              previous.cardId != _selectedSavedCard?.id &&
                  mode == PurchaseMode.savedCard)) {
        AppToast.warning(
          context,
          'Compra pendiente',
          'Consulta la operación anterior en Mis pedidos antes de cambiar de método.',
        );
        context.go(
          AppRoutes.purchase,
          extra: PurchaseRouteArgs(attemptId: previous.attemptId),
        );
        return;
      }
      if (previous == null && quotation.paymentMethod == 'MERCADO_PAGO') {
        final caps =
            await ref.read(paymentGatewayAdapterProvider).getCapabilities();
        // Con 3DS_2_0 solo se ofrece el pago nativo si esta compilación puede
        // presentar el desafío. Un valor fuera del contrato lo bloquea.
        final threeDsReady = mode == PurchaseMode.checkoutPro ||
            !caps.isThreeDsChallengeEnabled ||
            (await ref
                    .read(nativePaymentBridgeProvider)
                    .getNativeCapabilities())['threeDsSupported'] ==
                true;
        if (!mounted || ref.read(authProvider).profile?.id != account) return;
        if (mode == PurchaseMode.checkoutPro
            ? !caps.checkoutProAvailable || !AppConfig.offersCheckoutPro
            : !AppConfig.supportsNativeCardFlow ||
                !caps.canPayWithNativeCard ||
                caps.supportedBrands.isEmpty ||
                !caps.hasKnownAdditionalAuthentication ||
                !threeDsReady ||
                (mode == PurchaseMode.savedCard &&
                    (!caps.canEnrollSavedCards ||
                        _selectedSavedCard?.isUsable != true))) {
          await _selectPayment();
          return;
        }
        // Cada pedido con intención nativa pendiente se revalida con el
        // servidor. Un cierre sin cargo se libera; un rechazo definitivo se
        // retoma en el mismo pedido; lo incierto sigue bloqueando.
        final coordinator = ref.read(financialCoordinatorProvider);
        final orders = {
          for (final e in await coordinator.journal.listAll())
            if (e.orderId != null) e.orderId!,
        };
        for (final order in orders) {
          PaymentOutcome? verdict;
          try {
            final tracking = await ref
                .read(ordersRepositoryProvider)
                .getOrderTracking(order);
            verdict = await coordinator.verify(
              order: order,
              amount: tracking.total.toApiDecimal(),
            );
          } catch (_) {
            verdict = null;
          }
          if (!mounted || ref.read(authProvider).profile?.id != account) return;
          if (verdict == PaymentOutcome.closed) {
            await journal.remove(orderId: order);
            continue;
          }
          final target = await referenceForOrder(journal, order, native: true);
          if (!mounted || ref.read(authProvider).profile?.id != account) return;
          if (verdict == PaymentOutcome.retry) {
            AppToast.warning(
              context,
              'Tienes un pago rechazado',
              'No se realizó ningún cargo. Puedes volver a pagar tu pedido.',
            );
          } else {
            AppToast.warning(
              context,
              'Estamos confirmando un pago anterior',
              'No realices otro pago mientras verificamos esa operación.',
            );
          }
          context.go(
            AppRoutes.purchase,
            extra: PurchaseRouteArgs(
              attemptId: target.attemptId,
              orderId: order,
            ),
          );
          return;
        }
      }
      if (!mounted || ref.read(authProvider).profile?.id != account) return;
      final reference = previous ??
          PurchaseReference.begin(
            quotation.quotationId,
            quotation.paymentMethod,
            cart,
            mode: mode,
            cardId:
                mode == PurchaseMode.savedCard ? _selectedSavedCard?.id : null,
          );
      if (previous == null) {
        await journal.save(reference);
      }
      if (!mounted || ref.read(authProvider).profile?.id != account) return;
      final start = previous == null || previous.order == null;
      final args = PurchaseRouteArgs(
        attemptId: reference.attemptId,
        // Sin pedido confirmado, continuar con la misma referencia es
        // idempotente (misma llave de confirmación): se reanuda la compra.
        // Con pedido, solo se consulta la operación pendiente.
        start: start,
      );
      if (!start) {
        context.go(AppRoutes.purchase, extra: args);
        return;
      }
      // La compra se procesa sobre esta pantalla: el botón conserva su
      // animación hasta el resultado. Si el usuario cierra el formulario sin
      // enviar el pago, vuelve aquí con el carrito intacto.
      final result = await context.push<Object?>(
        AppRoutes.purchase,
        extra: args,
      );
      if (!mounted || ref.read(authProvider).profile?.id != account) return;
      if (result == PurchaseScreen.abandonedResult) {
        AppToast.info(
          context,
          'Pago cancelado',
          'No se realizó ningún cargo. Tu carrito sigue listo.',
        );
        setState(() => _confirming = false);
        await _fetchQuotation();
      }
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Compra pendiente',
          'No pudimos guardar la referencia de compra.',
        );
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _selectPayment() async {
    final initial = CheckoutPaymentSelection(
      paymentMethod: _paymentMethod ?? _offers.keys.first,
      mode: _paymentMethod == 'MERCADO_PAGO'
          ? _cardMode
          : CheckoutCardMode.alternative,
      savedCard: _selectedSavedCard,
    );
    final selection = await AppBottomSheet.show<CheckoutPaymentSelection>(
      context: context,
      title: 'Métodos de pago',
      child: CheckoutPaymentSelectorSheet(
        availableOffers: _offers.keys.toSet(),
        initialSelection: initial,
      ),
    );
    if (!mounted || selection == null) return;
    if (!_offers.containsKey(selection.paymentMethod)) return;
    setState(() {
      _paymentMethod = selection.paymentMethod;
      _cardMode = selection.mode;
      _selectedSavedCard = selection.savedCard;
      _quotation = _offers[selection.paymentMethod];
    });
  }

  void _goTo(int step) {
    if (step == _step) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _forward = step > _step;
      _step = step;
    });
  }

  bool get _paymentReady {
    final quote = _quotation;
    if (quote == null || _paymentMethod == null) return false;
    if (_paymentMethod == 'MERCADO_PAGO') {
      return _cardMode != CheckoutCardMode.alternative &&
          (_cardMode != CheckoutCardMode.savedCard ||
              _selectedSavedCard?.isUsable == true);
    }
    return _offers.containsKey(_paymentMethod);
  }

  void _onSelection(CheckoutPaymentSelection? selection) {
    if (!mounted) return;
    setState(() {
      if (selection == null || !_offers.containsKey(selection.paymentMethod)) {
        _cardMode = CheckoutCardMode.alternative;
        if (_paymentMethod == 'MERCADO_PAGO') _selectedSavedCard = null;
        return;
      }
      _paymentMethod = selection.paymentMethod;
      _cardMode = selection.mode;
      _selectedSavedCard = selection.savedCard;
      _quotation = _offers[selection.paymentMethod];
    });
  }

  Future<void> _changeAddress(int? current) async {
    final picked = await context.push<int>(
      AppRoutes.addresses,
      extra: current ?? true,
    );
    if (picked != null && mounted) {
      setState(() => _selectedAddressId = picked);
      await _fetchQuotation();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final branch = ref.watch(activeBranchProvider);
    final addresses =
        ref.watch(addressesProvider).valueOrNull ?? const <CustomerAddress>[];
    final homeDelivery = _modality == 'DOMICILIO';
    final selectedAddress =
        addresses.where((a) => a.id == _selectedAddressId).firstOrNull;
    final quote = _quotation;
    final availableBranches =
        ref.watch(branchesProvider).valueOrNull ?? const [];
    final assigned =
        availableBranches.where((b) => b.id == quote?.branchId).firstOrNull;

    ref.listen(cartProvider, (_, __) {
      if (!_confirming) _fetchQuotation();
    });
    ref.listen(activeBranchProvider.select((branch) => branch?.id), (_, __) {
      if (!_confirming && !homeDelivery) _fetchQuotation();
    });
    ref.listen(addressesProvider, (before, after) {
      if (_confirming ||
          !homeDelivery ||
          after.isLoading ||
          after.valueOrNull == before?.valueOrNull) {
        return;
      }
      final updated = after.valueOrNull;
      if (updated != null &&
          !updated.any((address) => address.id == _selectedAddressId)) {
        _selectedAddressId = null;
      }
      _fetchQuotation();
    });

    // Una cotización invalidada (carrito, domicilio o sucursal) devuelve al
    // paso de entrega: nunca se muestra un importe antiguo como vigente.
    if (_step > 0 && !_confirming && (quote == null || _loadingQuote)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _step > 0 && (_quotation == null || _loadingQuote)) {
          setState(() {
            _forward = false;
            _step = 0;
          });
        }
      });
    }

    final title = const [
      'Finaliza tu compra',
      'Método de pago',
      'Confirma tu compra',
    ][_step];

    final Widget content = switch (_step) {
      0 => _deliveryStep(
          context,
          homeDelivery: homeDelivery,
          selectedAddress: selectedAddress,
          branch: branch,
          assignedName: assigned?.name,
          branches: availableBranches.where((b) => b.active).toList(),
          quote: quote,
          cartEmpty: cart.isEmpty,
        ),
      1 => _paymentStep(context, quote!),
      _ => _confirmStep(
          context,
          quote: quote!,
          homeDelivery: homeDelivery,
          selectedAddress: selectedAddress,
          pickupName: branch?.name,
          assignedName: assigned?.name,
        ),
    };

    final Widget action = switch (_step) {
      0 => V5PrimaryButton(
          label: 'Continuar',
          onPressed: quote != null && !_loadingQuote && _offers.isNotEmpty
              ? () => _goTo(1)
              : null,
        ),
      1 => V5PrimaryButton(
          label: 'Continuar',
          onPressed: _paymentReady ? () => _goTo(2) : null,
        ),
      _ => MorphingPayButton(
          label: 'Pagar ${quote!.total.format()}',
          processing: _confirming,
          onPressed: !_confirming && !_loadingQuote && _paymentReady
              ? _confirmOrder
              : null,
        ),
    };

    return PopScope(
      canPop: _step == 0 && !_confirming,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_confirming && _step > 0) _goTo(_step - 1);
      },
      child: Scaffold(
        backgroundColor: OrderColors.background(context),
        appBar: OrdersTopBar(title: title),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              V5Spacing.lg,
              V5Spacing.sm,
              V5Spacing.lg,
              V5Spacing.md,
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    action,
                    if (_step == 2) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.lock,
                            size: 13,
                            color: V5Colors.textSecondary(context),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Compra segura',
                            style: V5Typography.caption.copyWith(
                              color: V5Colors.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        body: AbsorbPointer(
          absorbing: _confirming,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      V5Spacing.lg,
                      V5Spacing.xs,
                      V5Spacing.lg,
                      V5Spacing.md,
                    ),
                    child: CheckoutStepper(current: _step),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: V5Motion.resolve(
                        context,
                        const Duration(milliseconds: 300),
                      ),
                      switchInCurve: V5Motion.decelerate,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, animation) {
                        final incoming = child.key == ValueKey(_step);
                        final dx = (_forward == incoming) ? 0.18 : -0.18;
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(
                              begin: Offset(dx, 0),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey(_step),
                        child: content,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _scroll(List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(
          V5Spacing.lg,
          0,
          V5Spacing.lg,
          V5Spacing.xxl,
        ),
        children: children,
      );

  Widget _deliveryStep(
    BuildContext context, {
    required bool homeDelivery,
    required CustomerAddress? selectedAddress,
    required Branch? branch,
    required String? assignedName,
    required List<Branch> branches,
    required Quotation? quote,
    required bool cartEmpty,
  }) {
    void setModality(String mode) {
      if (_modality == mode || _confirming) return;
      unawaited(HapticFeedback.selectionClick());
      setState(() => _modality = mode);
      _fetchQuotation();
    }

    return _scroll([
      const CheckoutLabel('¿Cómo deseas recibirlo?'),
      CheckoutOptionTile(
        icon: LucideIcons.truck,
        title: 'Envío a domicilio',
        selected: homeDelivery,
        onTap: () => setModality('DOMICILIO'),
      ),
      const SizedBox(height: V5Spacing.sm),
      CheckoutOptionTile(
        icon: LucideIcons.store,
        title: 'Recoger en sucursal',
        selected: !homeDelivery,
        onTap: () => setModality('RECOGIDA'),
      ),
      const SizedBox(height: V5Spacing.xl),
      AnimatedSize(
        duration:
            V5Motion.atLeastFrame(V5Motion.resolve(context, V5Motion.medium)),
        curve: V5Motion.standard,
        alignment: Alignment.topCenter,
        child: Column(
          key: ValueKey(_modality),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: homeDelivery
              ? [
                  _caps('DIRECCIÓN DE ENTREGA'),
                  if (selectedAddress != null)
                    _AddressSummary(
                      address: selectedAddress,
                      onChange: () => _changeAddress(selectedAddress.id),
                    )
                  else if (ref.watch(addressesProvider).valueOrNull == null &&
                      ref.watch(addressesProvider).isLoading)
                    const OrderSurface(
                      key: ValueKey('checkout-address-skeleton'),
                      padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Row(
                        children: [
                          ShimmerBox(
                            width: 18,
                            height: 18,
                            borderRadius: BorderRadius.all(Radius.circular(6)),
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SkeletonLine(width: 80, height: 14),
                                SizedBox(height: 8),
                                SkeletonLine(width: double.infinity),
                                SizedBox(height: 6),
                                SkeletonLine(width: 150, height: 11),
                              ],
                            ),
                          ),
                          SizedBox(width: 12),
                          SkeletonLine(width: 54, height: 14),
                        ],
                      ),
                    )
                  else
                    OrderSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Aún no eliges un domicilio.',
                            style: V5Typography.body.copyWith(
                              color: V5Colors.textSecondary(context),
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _changeAddress(null),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: V5Colors.burgundy,
                              side: const BorderSide(color: V5Colors.burgundy),
                              minimumSize: const Size.fromHeight(46),
                            ),
                            icon: const Icon(LucideIcons.plus, size: 16),
                            label: const Text('Elegir o agregar dirección'),
                          ),
                        ],
                      ),
                    ),
                  if (quote != null) ...[
                    const SizedBox(height: V5Spacing.md),
                    OrderSurface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sucursal asignada',
                            style: V5Typography.caption.copyWith(
                              color: V5Colors.textSecondary(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              assignedName ?? 'Sucursal #${quote.branchId}',
                              if (quote.distanceKm != null)
                                '${quote.distanceKm!.toStringAsFixed(1)} km por carretera',
                            ].join(' · '),
                            style: V5Typography.body.copyWith(
                              fontWeight: FontWeight.w700,
                              color: V5Colors.textPrimary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (branches.length > 1) ...[
                    const SizedBox(height: V5Spacing.sm),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        isExpanded: true,
                        value: branches.any((b) => b.id == _deliveryBranch)
                            ? _deliveryBranch
                            : 0,
                        style: V5Typography.caption.copyWith(
                          color: V5Colors.textSecondary(context),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 0,
                            child: Text('Sucursal más cercana disponible'),
                          ),
                          for (final b in branches)
                            DropdownMenuItem(
                              value: b.id,
                              child:
                                  Text(b.name, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: _confirming
                            ? null
                            : (id) {
                                setState(
                                  () => _deliveryBranch = id == 0 ? null : id,
                                );
                                _fetchQuotation();
                              },
                      ),
                    ),
                  ],
                ]
              : [
                  _caps('SUCURSAL DE RETIRO'),
                  if (branches.isEmpty)
                    Text(
                      'Consultando sucursales disponibles…',
                      style: V5Typography.caption.copyWith(
                        color: V5Colors.textSecondary(context),
                      ),
                    ),
                  for (final b in branches) ...[
                    CheckoutOptionTile(
                      icon: LucideIcons.store,
                      title: b.name,
                      subtitle: b.fullAddress,
                      selected: b.id == branch?.id,
                      onTap: _confirming || b.id == branch?.id
                          ? null
                          : () {
                              unawaited(HapticFeedback.selectionClick());
                              unawaited(
                                ref
                                    .read(selectedBranchIdProvider.notifier)
                                    .select(b.id),
                              );
                            },
                    ),
                    const SizedBox(height: V5Spacing.sm),
                  ],
                ],
        ),
      ),
      const SizedBox(height: V5Spacing.lg),
      if (_loadingQuote)
        const _QuoteSkeleton()
      else if (_commercialBlock)
        _PaymentUnavailableCard(
          message: _quoteError!,
          homeDelivery: homeDelivery,
          onChangeMode: () {
            setState(
              () => _modality = homeDelivery ? 'RECOGIDA' : 'DOMICILIO',
            );
            _fetchQuotation();
          },
          onChooseBranch: !homeDelivery &&
                  branches.any((candidate) => candidate.id != branch?.id)
              ? () => context.push(AppRoutes.branches)
              : null,
          onCart: () => context.go(AppRoutes.cart),
        )
      else if (_quoteError != null)
        _QuoteProblem(
          message: _quoteError!,
          routingFallback: _routingFallback,
          retry: _retryQuote,
          onPickup: () {
            setState(() {
              _modality = 'RECOGIDA';
              _paymentMethod = null;
            });
            _fetchQuotation();
          },
          onRetry: _fetchQuotation,
          onCart: !_retryQuote && (branch != null || selectedAddress != null)
              ? () => context.go(AppRoutes.cart)
              : null,
        )
      else if (quote != null) ...[
        Divider(height: 1, color: V5Colors.divider(context)),
        const SizedBox(height: V5Spacing.sm),
        CheckoutAmountRow(label: 'Subtotal', money: quote.subtotal),
        if (quote.discount.isPositive)
          CheckoutAmountRow(
            label: 'Descuento',
            money: quote.discount,
            prefix: '-',
          ),
        if (homeDelivery)
          CheckoutAmountRow(label: 'Envío', money: quote.shipping)
        else
          CheckoutAmountRow(
            label: 'Retiro en sucursal',
            text: quote.shipping.isZero ? 'Gratis' : null,
            money: quote.shipping.isZero ? null : quote.shipping,
            textColor: OrderColors.success,
          ),
        const SizedBox(height: V5Spacing.sm),
        QuoteExpirationIndicator(expiresAt: quote.expiresAt),
      ] else if (cartEmpty)
        const Text('No hay productos en el carrito.')
      else
        CheckoutAmountRow(
          label: homeDelivery ? 'Envío' : 'Retiro',
          text: 'Por cotizar',
        ),
    ]);
  }

  Widget _caps(String text) => Padding(
        padding: const EdgeInsets.only(bottom: V5Spacing.sm),
        child: Text(
          text,
          style: V5Typography.caption.copyWith(
            letterSpacing: 0.6,
            fontWeight: FontWeight.w600,
            color: V5Colors.textSecondary(context),
          ),
        ),
      );

  Widget _paymentStep(BuildContext context, Quotation quote) {
    final accent = OrderColors.accent(context);
    return _scroll([
      const SizedBox(height: V5Spacing.sm),
      Center(
        child: Text(
          'Total a pagar',
          style: V5Typography.caption.copyWith(
            color: V5Colors.textSecondary(context),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Center(
        child: AnimatedPriceText(
          money: quote.total,
          style: V5Typography.body.copyWith(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            color: accent,
          ),
        ),
      ),
      const SizedBox(height: V5Spacing.xl),
      const CheckoutLabel('Elige cómo pagar'),
      CheckoutPaymentSelectorSheet(
        key: ValueKey(_offers.keys.join(',')),
        embedded: true,
        availableOffers: _offers.keys.toSet(),
        initialSelection: CheckoutPaymentSelection(
          paymentMethod: _paymentMethod ?? _offers.keys.first,
          mode: _paymentMethod == 'MERCADO_PAGO'
              ? _cardMode
              : (_paymentMethod == null
                  ? CheckoutCardMode.alternative
                  : CheckoutCardMode.alternative),
          savedCard: _selectedSavedCard,
        ),
        onChanged: _onSelection,
      ),
      const SizedBox(height: V5Spacing.lg),
      const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.shieldCheck, size: 15, color: OrderColors.success),
          SizedBox(width: 6),
          Text(
            'Pago seguro y protegido',
            style: TextStyle(fontSize: 13, color: OrderColors.success),
          ),
        ],
      ),
    ]);
  }

  Widget _confirmStep(
    BuildContext context, {
    required Quotation quote,
    required bool homeDelivery,
    required CustomerAddress? selectedAddress,
    required String? pickupName,
    required String? assignedName,
  }) {
    final accent = OrderColors.accent(context);
    Widget change(VoidCallback onTap) => TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: accent,
            minimumSize: const Size(48, 40),
          ),
          child: const Text('Cambiar'),
        );
    final paymentLabel = _paymentMethod == 'MERCADO_PAGO'
        ? CheckoutPaymentSelection(
            paymentMethod: 'MERCADO_PAGO',
            mode: _cardMode,
            savedCard: _selectedSavedCard,
          ).displayLabel
        : _methods[_paymentMethod]?.$1 ?? 'Método de pago';

    return _scroll([
      OrderSurface(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            Icon(
              homeDelivery ? LucideIcons.truck : LucideIcons.store,
              size: 19,
              color: accent,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    homeDelivery ? 'Envío a domicilio' : 'Recoger en sucursal',
                    style: V5Typography.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: V5Colors.textPrimary(context),
                    ),
                  ),
                  Text(
                    homeDelivery
                        ? [
                            selectedAddress?.streetLine ?? '',
                            if (assignedName != null) 'Desde $assignedName',
                          ].where((e) => e.isNotEmpty).join(' · ')
                        : pickupName ?? '',
                    style: V5Typography.caption.copyWith(
                      color: V5Colors.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ),
            change(() => _goTo(0)),
          ],
        ),
      ),
      const SizedBox(height: V5Spacing.sm),
      OrderSurface(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            if (_selectedSavedCard case final card?
                when _cardMode == CheckoutCardMode.savedCard)
              CardBrandBadge(brand: card.brand, compact: true)
            else
              Icon(
                _methods[_paymentMethod]?.$3 ?? LucideIcons.wallet,
                size: 19,
                color: accent,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                paymentLabel,
                style: V5Typography.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: V5Colors.textPrimary(context),
                ),
              ),
            ),
            change(() => _goTo(1)),
          ],
        ),
      ),
      const SizedBox(height: V5Spacing.xl),
      const CheckoutLabel('Resumen del pedido'),
      for (final line in quote.items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              OrderProductThumb(productId: line.productId, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${line.quantity} × ${line.name}',
                  style: V5Typography.body.copyWith(
                    color: V5Colors.textPrimary(context),
                  ),
                ),
              ),
              PriceText(
                money: line.amount,
                style: V5Typography.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: V5Colors.textPrimary(context),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: V5Spacing.sm),
      Divider(height: 1, color: V5Colors.divider(context)),
      const SizedBox(height: V5Spacing.sm),
      CheckoutAmountRow(label: 'Subtotal', money: quote.subtotal),
      if (quote.discount.isPositive)
        CheckoutAmountRow(
          label: 'Descuento',
          money: quote.discount,
          prefix: '-',
        ),
      if (homeDelivery)
        CheckoutAmountRow(label: 'Envío', money: quote.shipping)
      else
        CheckoutAmountRow(
          label: 'Retiro en sucursal',
          text: quote.shipping.isZero ? 'Gratis' : null,
          money: quote.shipping.isZero ? null : quote.shipping,
          textColor: OrderColors.success,
        ),
      const SizedBox(height: V5Spacing.sm),
      Divider(height: 1, color: V5Colors.divider(context)),
      const SizedBox(height: V5Spacing.sm),
      CheckoutAmountRow(label: 'Total', money: quote.total, emphasized: true),
      const SizedBox(height: V5Spacing.md),
      QuoteExpirationIndicator(expiresAt: quote.expiresAt),
    ]);
  }
}

class _AddressSummary extends StatelessWidget {
  const _AddressSummary({required this.address, required this.onChange});
  final CustomerAddress address;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return OrderSurface(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(addressKindIcon(address.kind), size: 18, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  address.alias,
                  style: V5Typography.body.copyWith(
                    fontWeight: FontWeight.w700,
                    color: V5Colors.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  address.streetLine,
                  style: V5Typography.body.copyWith(
                    color: V5Colors.textPrimary(context),
                  ),
                ),
                Text(
                  address.areaLine,
                  style: V5Typography.caption.copyWith(
                    color: V5Colors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onChange,
            style: TextButton.styleFrom(foregroundColor: accent),
            child: const Text('Cambiar'),
          ),
        ],
      ),
    );
  }
}

class _QuoteSkeleton extends StatelessWidget {
  const _QuoteSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w) => Container(
          width: w,
          height: 12,
          decoration: BoxDecoration(
            color: const Color(0xFFEFE8E0),
            borderRadius: BorderRadius.circular(6),
          ),
        );
    return Semantics(
      label: 'Actualizando cotización',
      child: Column(
        children: [
          for (var i = 0; i < 2; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [bar(90), bar(70)],
              ),
            ),
        ],
      ),
    );
  }
}

class _QuoteProblem extends StatelessWidget {
  const _QuoteProblem({
    required this.message,
    required this.routingFallback,
    required this.retry,
    required this.onPickup,
    required this.onRetry,
    required this.onCart,
  });

  final String message;
  final bool routingFallback;
  final bool retry;
  final VoidCallback onPickup;
  final VoidCallback onRetry;
  final VoidCallback? onCart;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return OrderSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.info, size: 18, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: V5Typography.body.copyWith(
                      color: V5Colors.textPrimary(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (routingFallback || retry) ...[
            const SizedBox(height: V5Spacing.md),
            OutlinedButton(
              onPressed: routingFallback ? onPickup : onRetry,
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent),
                minimumSize: const Size.fromHeight(46),
              ),
              child: Text(routingFallback ? 'Cambiar a retiro' : 'Reintentar'),
            ),
          ],
          if (onCart != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: onCart,
                child: const Text('Volver al carrito'),
              ),
            ),
        ],
      ),
    );
  }
}

class _PaymentUnavailableCard extends StatelessWidget {
  const _PaymentUnavailableCard({
    required this.message,
    required this.homeDelivery,
    required this.onChangeMode,
    required this.onChooseBranch,
    required this.onCart,
  });

  final String message;
  final bool homeDelivery;
  final VoidCallback onChangeMode;
  final VoidCallback? onChooseBranch;
  final VoidCallback onCart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent =
        theme.brightness == Brightness.dark ? cs.primary : AppColors.burgundy;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(accent.withValues(alpha: .05), cs.surface),
        borderRadius: AppRadius.borderXl,
        border: Border.all(color: accent.withValues(alpha: .35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, color: accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Pago no disponible',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Text(message, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.burgundy,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
              ),
              onPressed: onChangeMode,
              icon: Icon(homeDelivery ? LucideIcons.store : LucideIcons.truck),
              label: Text(
                homeDelivery
                    ? 'Cambiar a retiro'
                    : 'Cambiar a entrega a domicilio',
              ),
            ),
            if (onChooseBranch != null) ...[
              const SizedBox(height: 6),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(
                    color: theme.brightness == Brightness.dark
                        ? Color.lerp(AppColors.burgundy, Colors.white, .48)!
                        : AppColors.burgundy,
                  ),
                  minimumSize: const Size(0, 48),
                ),
                onPressed: onChooseBranch,
                icon: const Icon(LucideIcons.store),
                label: const Text('Elegir otra sucursal'),
              ),
            ],
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onCart,
                icon: const Icon(LucideIcons.arrowLeft, size: 18),
                label: const Text('Volver al carrito'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
