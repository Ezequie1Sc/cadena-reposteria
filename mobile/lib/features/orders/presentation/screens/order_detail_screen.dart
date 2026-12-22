import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_shadows.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../checkout/presentation/providers/checkout_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../payments/data/commercial_payment.dart';
import '../../../payments/data/financial_coordinator.dart';
import '../providers/orders_provider.dart';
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

  ({String asset, String title, String subtitle})? _statusMascotFor(
    String status,
  ) {
    final normalized = status.toUpperCase();
    if (normalized == 'PREPARANDO') {
      return (
        asset: AppAssets.chefPreparingOrder,
        title: 'Tu pedido está en preparación',
        subtitle:
            'Nuestro equipo de repostería está preparando tus productos con cuidado.',
      );
    }
    if (normalized == 'LISTO' ||
        normalized == 'LISTO_PARA_RECOGER' ||
        normalized == 'LISTO_PARA_ENVIO') {
      return (
        asset: AppAssets.chefOrderReady,
        title: '¡Tu pedido está listo!',
        subtitle: normalized == 'LISTO_PARA_ENVIO'
            ? 'Tu pedido está listo para salir a entrega.'
            : 'Ya puedes pasar a recogerlo en la sucursal seleccionada.',
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(orderTrackingProvider(widget.orderId));
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppHeader(
        title: 'Seguimiento',
        actions: [
          IconButton(
            tooltip: 'Actualizar estado',
            onPressed: () =>
                ref.invalidate(orderTrackingProvider(widget.orderId)),
            icon: const Icon(LucideIcons.refreshCw, size: 18),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: AppLoadingIndicator()),
        error: (err, _) => AppErrorView(
          message: AppErrorView.describe(err),
          onRetry: () => ref.invalidate(orderTrackingProvider(widget.orderId)),
        ),
        data: (order) {
          final statusVisual = _statusMascotFor(order.status);
          final isLongFolio = order.folio.trim().length > 16;
          final displayFolio = abbreviateFolio(order.folio);

          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(orderTrackingProvider(widget.orderId)),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.xxl,
                  ),
                  children: [
                    if (statusVisual != null) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: context.dulce.creamSurface,
                          borderRadius: AppRadius.borderXl,
                          border: Border.all(color: context.dulce.border),
                        ),
                        child: Row(
                          children: [
                            Image.asset(
                              statusVisual.asset,
                              width: 78,
                              height: 78,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    statusVisual.title,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    statusVisual.subtitle,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: context.dulce.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],

                    // Tarjeta principal del pedido y folio compacto
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: AppRadius.borderXxl,
                        border: Border.all(color: context.dulce.border),
                        boxShadow:
                            isDark ? AppShadows.cardDark : AppShadows.cardLight,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'FOLIO DEL PEDIDO',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: context.dulce.textSecondary,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: AppRadius.borderSm,
                                  onTap: isLongFolio
                                      ? () => _showFullFolioDialog(order.folio)
                                      : null,
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 2),
                                    child: Text(
                                      displayFolio,
                                      key: const ValueKey('order-folio-text'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.titleLarge?.copyWith(
                                        color: cs.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (isLongFolio)
                                IconButton(
                                  tooltip: 'Ver folio completo',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      _showFullFolioDialog(order.folio),
                                  icon: Icon(
                                    LucideIcons.eye,
                                    size: 18,
                                    color: context.dulce.textSecondary,
                                  ),
                                ),
                              IconButton(
                                tooltip: 'Copiar folio completo',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _copyFolio(order.folio),
                                icon: Icon(
                                  LucideIcons.copy,
                                  size: 18,
                                  color: cs.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: [
                              OrderStatusBadge(status: order.status),
                              PaymentStatusBadge(status: order.paymentStatus),
                              DeliveryStatusBadge(modality: order.modality),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          const Divider(height: 1),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Icon(
                                switch (order.paymentMethod) {
                                  'MERCADO_PAGO' => LucideIcons.creditCard,
                                  'SPEI' => LucideIcons.landmark,
                                  'CONTRA_ENTREGA' => LucideIcons.banknote,
                                  _ => LucideIcons.wallet,
                                },
                                size: 16,
                                color: cs.primary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  switch (order.paymentMethod) {
                                    'MERCADO_PAGO' => 'Tarjeta · Mercado Pago',
                                    'CONTRA_ENTREGA' => 'Efectivo al recibir',
                                    'SPEI' => 'Transferencia SPEI',
                                    _ => 'Método de pago por confirmar'
                                  },
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (order.addressSummary != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  LucideIcons.mapPin,
                                  size: 16,
                                  color: context.dulce.textSecondary,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    order.addressSummary!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: context.dulce.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Línea de tiempo en tarjeta limpia
                    Text(
                      'Línea de tiempo',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: AppRadius.borderXl,
                        border: Border.all(color: context.dulce.border),
                        boxShadow:
                            isDark ? AppShadows.cardDark : AppShadows.cardLight,
                      ),
                      child: OrderTimeline(
                        steps: order.history
                            .map(
                              (e) => OrderTimelineStep(
                                status: e.status,
                                timestamp: e.createdAt,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Lista de productos estilizada
                    Text(
                      'Productos (${order.items.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: AppRadius.borderXl,
                        border: Border.all(color: context.dulce.border),
                        boxShadow:
                            isDark ? AppShadows.cardDark : AppShadows.cardLight,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < order.items.length; i++) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: context.dulce.searchFill,
                                      borderRadius: AppRadius.borderMd,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '×${order.items[i].quantity}',
                                      style:
                                          theme.textTheme.labelMedium?.copyWith(
                                        color: cs.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Text(
                                      order.items[i].name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Text(
                                    order.items[i].amount.format(),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (i < order.items.length - 1)
                              const Divider(height: 1),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Resumen financiero en tarjeta
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: AppRadius.borderXl,
                        border: Border.all(color: context.dulce.border),
                        boxShadow:
                            isDark ? AppShadows.cardDark : AppShadows.cardLight,
                      ),
                      child: CheckoutSummary(
                        subtotal: order.subtotal,
                        discount: order.discount,
                        shipping: order.shipping,
                        total: order.total,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    if (order.paymentMethod == 'MERCADO_PAGO' &&
                        order.status != 'CANCELADO') ...[
                      AppPrimaryButton(
                        label: 'Consultar pago con tarjeta',
                        icon: LucideIcons.creditCard,
                        onPressed: () async {
                          final owner = ref.read(authProvider).profile?.id;
                          if (owner == null) return;
                          final journal =
                              ref.read(purchaseJournalProvider(owner));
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
                      const SizedBox(height: AppSpacing.md),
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
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (order.billing case final billing?) ...[
                      if (billing.status == null)
                        AppOutlinedButton(
                          label: 'Solicitar factura',
                          icon: LucideIcons.fileText,
                          onPressed: () async {
                            final account = ref.read(authProvider).profile?.id;
                            if (account == null) return;
                            final sent = await Navigator.of(context).push<bool>(
                              MaterialPageRoute<bool>(
                                builder: (_) => InvoiceRequestScreen(
                                  accountId: account,
                                  billing: billing,
                                  orderId: order.orderId,
                                ),
                              ),
                            );
                            if (!context.mounted ||
                                ref.read(authProvider).profile?.id != account) {
                              return;
                            }
                            ref.invalidate(
                              orderTrackingProvider(order.orderId),
                            );
                            if (sent == true) {
                              AppToast.success(
                                context,
                                'Solicitud registrada',
                                'Consulta el estado en este pedido.',
                              );
                            }
                          },
                        )
                      else
                        Text(
                          switch (billing.status) {
                            'EMITIDA' =>
                              'Factura emitida. Contacta a la repostería para obtener los archivos fiscales.',
                            'CANCELADA' => 'Solicitud de factura cancelada',
                            _ => 'Factura pendiente de emisión',
                          },
                          style: theme.textTheme.titleSmall,
                        ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (order.ticketId != null) ...[
                      AppOutlinedButton(
                        label: 'Ver ticket comercial',
                        icon: LucideIcons.fileText,
                        onPressed: () =>
                            context.push(AppRoutes.ticket(order.ticketId!)),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (order.canCustomerCancel)
                      AppOutlinedButton(
                        label:
                            _cancelling ? 'Cancelando...' : 'Cancelar pedido',
                        icon: LucideIcons.xCircle,
                        onPressed: _cancelling ? null : _cancelOrder,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
