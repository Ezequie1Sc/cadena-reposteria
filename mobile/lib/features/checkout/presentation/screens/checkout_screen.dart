import '../../../payments/domain/services/payment_gateway_adapter.dart';
import '../../../payments/data/financial_coordinator.dart';
import '../../../../core/config/app_config.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/localization/commerce_localizations.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_durations.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_shadows.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../addresses/domain/entities/customer_address.dart';
import '../../../orders/presentation/providers/orders_provider.dart';
import '../../../addresses/presentation/providers/addresses_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../branches/presentation/providers/branches_provider.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../payments/data/commercial_payment.dart';
import '../../../payments/domain/entities/saved_card.dart';
import '../../../payments/presentation/payment_visual.dart';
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
      context.go(
        AppRoutes.purchase,
        extra: PurchaseRouteArgs(
          attemptId: reference.attemptId,
          // Sin pedido confirmado, continuar con la misma referencia es
          // idempotente (misma llave de confirmación): se reanuda la compra.
          // Con pedido, solo se consulta la operación pendiente.
          start: previous == null || previous.order == null,
        ),
      );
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

  String get _selectedPaymentSubtitle {
    if (_offers.isEmpty) {
      return _commercialBlock
          ? 'Sin métodos habilitados'
          : 'Pendiente de cotización';
    }
    if (_paymentMethod == null) return 'Seleccionar método de pago';
    if (_paymentMethod == 'MERCADO_PAGO') {
      return CheckoutPaymentSelection(
        paymentMethod: 'MERCADO_PAGO',
        mode: _cardMode,
        savedCard: _selectedSavedCard,
      ).displayLabel;
    }
    return _methods[_paymentMethod]?.$1 ?? 'Seleccionar método de pago';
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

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

    return Scaffold(
      appBar: AppHeader(title: context.commerceText.checkoutTitle),
      bottomNavigationBar: quote == null
          ? null
          : AppStickyActionBar(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OverflowBar(
                        alignment: MainAxisAlignment.spaceBetween,
                        spacing: AppSpacing.sm,
                        children: [
                          Text('Total', style: theme.textTheme.titleMedium),
                          PriceText(
                            money: quote.total,
                            includeCurrencyCode: true,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          onPressed: !_confirming && !_loadingQuote
                              ? _confirmOrder
                              : null,
                          child: _confirming
                              ? const PaymentDots()
                              : Text(
                                  switch (_paymentMethod) {
                                    'MERCADO_PAGO' => 'Continuar al pago',
                                    'SPEI' => 'Ver datos de transferencia',
                                    _ => 'Confirmar pedido'
                                  },
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      body: AbsorbPointer(
        absorbing: _confirming,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: [
                // Indicador editorial de pasos
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    const _StepChip(label: 'Entrega', active: true),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '·',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    _StepChip(label: 'Pago', active: _offers.isNotEmpty),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '·',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const _StepChip(label: 'Confirmación', active: false),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Tarjeta desplegable de resumen de productos
                Container(
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: AppRadius.borderXl,
                    border: Border.all(color: context.dulce.border),
                    boxShadow:
                        isDark ? AppShadows.cardDark : AppShadows.cardLight,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    leading: cart.items.isEmpty
                        ? null
                        : AppNetworkImage(
                            imageUrl: cart.items.first.imageUrl,
                            width: 48,
                            height: 48,
                            borderRadius: AppRadius.borderMd,
                          ),
                    title: Text(
                      context.commerceText
                          .checkoutProductCount(cart.totalUnits),
                      style: theme.textTheme.titleMedium,
                    ),
                    subtitle: Text(
                      context.commerceText.viewDetails,
                      style: theme.textTheme.bodySmall,
                    ),
                    children: [
                      const Divider(height: 1),
                      if (quote != null)
                        for (final line in quote.items)
                          _OrderLine(
                            name: line.name,
                            quantity: line.quantity,
                            amount: line.amount,
                          )
                      else
                        for (final item in cart.items)
                          _OrderLine(name: item.name, quantity: item.quantity),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),

                Text(
                  'Entrega',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: cs.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm + 2),
                DeliveryMethodSelector(
                  selectedModality: _modality,
                  onSelect: (mode) {
                    if (_modality == mode) return;
                    setState(() {
                      _modality = mode;
                    });
                    _fetchQuotation();
                  },
                ),
                const SizedBox(height: AppSpacing.md),

                // Tarjeta elevada de sucursal o dirección
                TweenAnimationBuilder<double>(
                  key: ValueKey(_modality),
                  tween: Tween(begin: 0.85, end: 1),
                  duration: AppDurations.resolve(context, AppDurations.micro),
                  builder: (_, opacity, child) =>
                      Opacity(opacity: opacity, child: child),
                  child: _CheckoutInfoCard(
                    icon: homeDelivery ? LucideIcons.mapPin : LucideIcons.store,
                    title: homeDelivery
                        ? selectedAddress?.alias ?? '¿Dónde entregamos?'
                        : branch?.name ?? 'Selecciona una sucursal',
                    subtitle: homeDelivery
                        ? selectedAddress?.formattedLine ??
                            'Elige una dirección'
                        : branch?.fullAddress ?? 'Retiro en sucursal',
                    trailing: Text(
                      'Cambiar',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () async {
                      if (!homeDelivery) {
                        await context.push<int>(AppRoutes.branches);
                        return;
                      }
                      final picked = await context.push<int>(
                        AppRoutes.addresses,
                        extra: true,
                      );
                      if (picked != null && mounted) {
                        setState(() => _selectedAddressId = picked);
                        await _fetchQuotation();
                      }
                    },
                  ),
                ),
                if (homeDelivery && availableBranches.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  DropdownButton<int>(
                    isExpanded: true,
                    value: availableBranches
                            .any((b) => b.active && b.id == _deliveryBranch)
                        ? _deliveryBranch
                        : 0,
                    items: [
                      const DropdownMenuItem(
                        value: 0,
                        child: Text('Sucursal más cercana disponible'),
                      ),
                      for (final b in availableBranches.where((b) => b.active))
                        DropdownMenuItem(
                          value: b.id,
                          child: Text(b.name, overflow: TextOverflow.ellipsis),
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
                ],
                const SizedBox(height: AppSpacing.xl),

                Text(
                  'Pago',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: cs.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm + 2),
                _CheckoutInfoCard(
                  key: const ValueKey('checkout-payment-method-card'),
                  icon: _methods[_paymentMethod]?.$3 ?? LucideIcons.wallet,
                  title: 'Método de pago',
                  subtitle: _selectedPaymentSubtitle,
                  trailing: _offers.isEmpty
                      ? null
                      : Text(
                          'Cambiar',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                  onTap: _offers.isEmpty ? null : _selectPayment,
                ),
                const SizedBox(height: AppSpacing.lg),

                if (_loadingQuote)
                  const ClipRRect(
                    borderRadius: AppRadius.borderPill,
                    child: LinearProgressIndicator(
                      minHeight: 5,
                      semanticsLabel: 'Actualizando cotización',
                    ),
                  )
                else if (_commercialBlock)
                  _PaymentUnavailableCard(
                    message: _quoteError!,
                    homeDelivery: homeDelivery,
                    onChangeMode: () {
                      setState(
                        () =>
                            _modality = homeDelivery ? 'RECOGIDA' : 'DOMICILIO',
                      );
                      _fetchQuotation();
                    },
                    onChooseBranch: !homeDelivery &&
                            (ref.watch(branchesProvider).valueOrNull?.any(
                                      (candidate) =>
                                          candidate.active &&
                                          candidate.id != branch?.id,
                                    ) ??
                                false)
                        ? () => context.push(AppRoutes.branches)
                        : null,
                    onCart: () => context.go(AppRoutes.cart),
                  )
                else if (_quoteError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: AppRadius.borderXl,
                      border: Border.all(color: context.dulce.border),
                      boxShadow:
                          isDark ? AppShadows.cardDark : AppShadows.cardLight,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                LucideIcons.info,
                                size: 18,
                                color: cs.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  _quoteError!,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_routingFallback) ...[
                          const SizedBox(height: AppSpacing.md),
                          AppOutlinedButton(
                            label: 'Cambiar a retiro',
                            onPressed: () {
                              setState(() {
                                _modality = 'RECOGIDA';
                                _paymentMethod = null;
                              });
                              _fetchQuotation();
                            },
                          ),
                        ] else if (_retryQuote) ...[
                          const SizedBox(height: AppSpacing.md),
                          AppOutlinedButton(
                            label: 'Reintentar',
                            onPressed: _fetchQuotation,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!_retryQuote &&
                      (branch != null || selectedAddress != null))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => context.go(AppRoutes.cart),
                        child: const Text('Volver al carrito'),
                      ),
                    ),
                ] else if (quote != null) ...[
                  if (homeDelivery && quote.distanceKm != null)
                    Text(
                      "${assigned?.name ?? 'Sucursal #${quote.branchId}'} · ${quote.distanceKm!.toStringAsFixed(2)} km por carretera",
                    ),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: AppRadius.borderXl,
                      border: Border.all(color: context.dulce.border),
                      boxShadow:
                          isDark ? AppShadows.cardDark : AppShadows.cardLight,
                    ),
                    child: CheckoutSummary(
                      subtotal: quote.subtotal,
                      discount: quote.discount,
                      shipping: quote.shipping,
                      total: quote.total,
                      showTotal: false,
                      shippingLabel: homeDelivery ? 'Envío' : 'Retiro',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  QuoteExpirationIndicator(expiresAt: quote.expiresAt),
                ] else if (cart.isEmpty)
                  const Text('No hay productos en el carrito.'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepChip extends StatelessWidget {
  const _StepChip({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: active ? cs.primary : context.dulce.textSecondary,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
    );
  }
}

class _CheckoutInfoCard extends StatelessWidget {
  const _CheckoutInfoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stackAction = MediaQuery.textScalerOf(context).scale(16) >= 24;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: AppRadius.borderXl,
        border: Border.all(color: context.dulce.border),
        boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.borderXl,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 19, color: cs.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (stackAction && trailing != null) trailing!,
                    ],
                  ),
                ),
                if (!stackAction && trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrderLine extends StatelessWidget {
  const _OrderLine({required this.name, required this.quantity, this.amount});

  final String name;
  final int quantity;
  final Money? amount;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text('$quantity × $name'),
        subtitle: amount == null ? null : PriceText(money: amount!),
      );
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
