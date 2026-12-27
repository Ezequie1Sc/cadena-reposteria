import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../checkout/presentation/providers/checkout_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../payments/data/commercial_payment.dart';
import '../../../payments/data/financial_coordinator.dart';
import '../../domain/entities/order_tracking.dart';
import '../providers/orders_provider.dart';
import '../widgets/order_tracking_widgets.dart';
import '../widgets/orders_ui.dart';
import 'invoice_request_screen.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});
  final int orderId;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  bool _cancelling = false;

  /// Abrevia folios largos (ej. `PED-D3343037D8A24B24BD0F82BB0724` ->
  /// `PED-D334…0724`) para evitar saltos de línea rotos en pantallas angostas.
  static String abbreviateFolio(String folio) {
    final trimmed = folio.trim();
    if (trimmed.length <= 16) return trimmed;
    return '${trimmed.substring(0, 8)}…${trimmed.substring(trimmed.length - 4)}';
  }

  void _copyFolio(String folio) {
    Clipboard.setData(ClipboardData(text: folio));
    AppToast.info(context, 'Folio copiado', folio);
  }

  void _showFullFolioDialog(String folio) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Folio completo'),
        content: SelectableText(
          folio,
          style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _copyFolio(folio);
            },
            child: const Text('Copiar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelOrder() async {
    if (_cancelling) return;
    final account = ref.read(authProvider).profile?.id;
    final order = ref.read(orderTrackingProvider(widget.orderId)).valueOrNull;
    if (account == null || order == null || !order.canCustomerCancel) return;
    final confirm = await AppConfirmationDialog.show(
      context: context,
      title: 'Cancelar pedido',
      message:
          'Solo es posible cancelar reservas pendientes antes de su confirmación o preparación. ¿Deseas continuar?',
      confirmLabel: 'Sí, cancelar',
      destructive: true,
    );
    if (!confirm ||
        !mounted ||
        _cancelling ||
        account != ref.read(authProvider).profile?.id) {
      return;
    }

    setState(() => _cancelling = true);
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final updatedAt =
          await ref.read(ordersRepositoryProvider).cancelOrder(order.orderId);
      if (container.read(authProvider).profile?.id != account) return;
      container.read(confirmedCancellationsProvider.notifier).update(
            (previous) => {
              ...previous,
              order.orderId: order.withConfirmedCancellation(updatedAt),
            },
          );
      if (!mounted) return;
      ref.read(notificationsProvider.notifier).recordEvent(
            title: 'Pedido #${widget.orderId} cancelado',
            message: 'La cancelación fue confirmada por el servidor.',
            orderId: widget.orderId,
          );
      if (mounted) {
        AppToast.success(
          context,
          'Pedido cancelado',
          'El servidor confirmó la cancelación.',
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        AppToast.error(context, 'No fue posible cancelar', e.message);
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(orderTrackingProvider(widget.orderId));

    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: OrdersTopBar(
        title: 'Tu pedido',
        actions: [
          IconButton(
            tooltip: 'Actualizar estado',
            onPressed: () =>
                ref.invalidate(orderTrackingProvider(widget.orderId)),
            icon: Icon(
              LucideIcons.refreshCw,
              size: 18,
              color: OrderColors.accent(context),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const OrderTrackingSkeleton(),
        error: (err, _) => AppErrorView(
          message: AppErrorView.describe(err),
          onRetry: () => ref.invalidate(orderTrackingProvider(widget.orderId)),
        ),
        data: (order) => RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(orderTrackingProvider(widget.orderId)),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  V5Spacing.lg,
                  V5Spacing.xs,
                  V5Spacing.lg,
                  V5Spacing.xxl + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  OrderStatusHero(
                    order: order,
                    displayFolio: abbreviateFolio(order.folio),
                    onCopy: () => _copyFolio(order.folio),
                    onShowFull: order.folio.trim().length > 16
                        ? () => _showFullFolioDialog(order.folio)
                        : null,
                  ),
                  const SizedBox(height: V5Spacing.xl),
                  const OrderSectionTitle('Estado de tu pedido'),
                  const SizedBox(height: V5Spacing.md),
                  OrderProgressStepper(order: order),
                  const SizedBox(height: V5Spacing.xl),
                  OrderDeliveryAndPayment(order: order),
                  const SizedBox(height: V5Spacing.xl),
                  const OrderSectionTitle('Tu compra'),
                  const SizedBox(height: V5Spacing.sm),
                  OrderSurface(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V5Spacing.md,
                      vertical: V5Spacing.xs,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < order.items.length; i++) ...[
                          OrderLineTile(line: order.items[i]),
                          if (i < order.items.length - 1)
                            Divider(
                              height: 1,
                              color: V5Colors.border(context),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: V5Spacing.md),
                  OrderSurface(
                    child: CheckoutSummary(
                      subtotal: order.subtotal,
                      discount: order.discount,
                      shipping: order.shipping,
                      total: order.total,
                    ),
                  ),
                  const SizedBox(height: V5Spacing.xl),
                  ..._paymentActions(context, order),
                  OrderDocumentActions(
                    order: order,
                    onTicket: order.ticketId == null
                        ? null
                        : () => context.push(AppRoutes.ticket(order.ticketId!)),
                    onInvoice:
                        order.billing != null && order.billing!.status == null
                            ? () => _openInvoice(context, order)
                            : null,
                  ),
                  if (order.canCustomerCancel) ...[
                    const SizedBox(height: V5Spacing.md),
                    AppOutlinedButton(
                      label: _cancelling ? 'Cancelando...' : 'Cancelar pedido',
                      icon: LucideIcons.xCircle,
                      onPressed: _cancelling ? null : _cancelOrder,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openInvoice(BuildContext context, OrderTracking order) async {
    final billing = order.billing;
    final account = ref.read(authProvider).profile?.id;
    if (account == null || billing == null) return;
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => InvoiceRequestScreen(
          accountId: account,
          billing: billing,
          orderId: order.orderId,
          total: order.total,
        ),
      ),
    );
    if (!context.mounted || ref.read(authProvider).profile?.id != account) {
      return;
    }
    ref.invalidate(orderTrackingProvider(order.orderId));
    if (sent == true) {
      AppToast.success(
        context,
        'Solicitud registrada',
        'Consulta el estado en este pedido.',
      );
    }
  }

  List<Widget> _paymentActions(BuildContext context, OrderTracking order) {
    return [
      if (order.paymentMethod == 'MERCADO_PAGO' &&
          order.status != 'CANCELADO') ...[
        AppPrimaryButton(
          label: 'Consultar pago con tarjeta',
          icon: LucideIcons.creditCard,
          onPressed: () async {
            final owner = ref.read(authProvider).profile?.id;
            if (owner == null) return;
            final journal = ref.read(purchaseJournalProvider(owner));
            try {
              final native = await ref
                      .read(financialCoordinatorProvider)
                      .journal
                      .findPendingForOrder(order.orderId) !=
                  null;
              final target = await referenceForOrder(
                journal,
                order.orderId,
                native: native,
              );
              if (context.mounted &&
                  ref.read(authProvider).profile?.id == owner) {
                context.go(
                  AppRoutes.purchase,
                  extra: PurchaseRouteArgs(
                    attemptId: target.attemptId,
                    orderId: order.orderId,
                    start: false,
                  ),
                );
              }
            } catch (_) {
              if (context.mounted) {
                AppToast.error(
                  context,
                  'No se pudo recuperar el pago',
                  'Inténtalo de nuevo.',
                );
              }
            }
          },
        ),
        const SizedBox(height: V5Spacing.md),
      ],
      if (order.needsSpeiReference &&
          ref.watch(transferInstructionsProvider).valid) ...[
        AppPrimaryButton(
          label: 'Registrar referencia SPEI',
          icon: LucideIcons.landmark,
          onPressed: () => context.push(
            AppRoutes.speiPayment(order.orderId),
            extra: order.total.toApiDecimal(),
          ),
        ),
        const SizedBox(height: V5Spacing.md),
      ],
    ];
  }
}
