import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../branches/presentation/providers/branches_provider.dart';
import '../../../checkout/domain/entities/quotation.dart';
import '../../domain/entities/order_tracking.dart';
import 'orders_ui.dart';

class OrderSectionTitle extends StatelessWidget {
  const OrderSectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text,
          style: V5Typography.body.copyWith(
            color: V5Colors.textPrimary(context),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

/// Tarjeta protagonista borgoña con el estado actual real del pedido.
class OrderStatusHero extends StatelessWidget {
  const OrderStatusHero({
    super.key,
    required this.order,
    required this.displayFolio,
    required this.onCopy,
    required this.onShowFull,
  });

  final OrderTracking order;
  final String displayFolio;
  final VoidCallback onCopy;
  final VoidCallback? onShowFull;

  @override
  Widget build(BuildContext context) {
    final visual = orderStatusVisual(order.status, modality: order.modality);
    final latest = order.history.isEmpty
        ? null
        : order.history
            .reduce((a, b) => b.createdAt.isAfter(a.createdAt) ? b : a)
            .createdAt;
    const white70 = Color(0xB3FFFFFF);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 8, 6),
      decoration: BoxDecoration(
        color: V5Colors.burgundy,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: V5Colors.burgundy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(visual.icon, color: Colors.white, size: 21),
              ),
              const Spacer(),
              if (latest != null)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    DateFormat('d MMM yyyy', 'es_MX').format(latest.toLocal()),
                    style: const TextStyle(
                      color: white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            order.status == 'CONFIRMADO' ? '¡Pedido confirmado!' : visual.label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Text(
              visual.description,
              style: const TextStyle(color: white70, fontSize: 13, height: 1.4),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child:
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.2)),
          ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onShowFull,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      displayFolio,
                      key: const ValueKey('order-folio-text'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
              ),
              if (onShowFull != null)
                IconButton(
                  tooltip: 'Ver folio completo',
                  visualDensity: VisualDensity.compact,
                  onPressed: onShowFull,
                  icon: const Icon(LucideIcons.eye, size: 17, color: white70),
                ),
              IconButton(
                tooltip: 'Copiar folio completo',
                visualDensity: VisualDensity.compact,
                onPressed: onCopy,
                icon: const Icon(
                  LucideIcons.copy,
                  size: 17,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Progreso horizontal construido exclusivamente con los estados reales del
/// flujo de FastAPI y las fechas registradas en el historial.
class OrderProgressStepper extends StatelessWidget {
  const OrderProgressStepper({super.key, required this.order});

  final OrderTracking order;

  static List<(String, Set<String>)> stepsFor(String modality) => [
        ('Recibido', const {'RECIBIDO', 'PENDIENTE'}),
        ('Confirmado', const {'CONFIRMADO'}),
        ('Preparando', const {'PREPARANDO'}),
        if (modality.toUpperCase() == 'DOMICILIO') ...[
          ('Listo', const {'LISTO_PARA_ENVIO'}),
          ('En camino', const {'EN_CAMINO', 'ENTREGA_FALLIDA'}),
        ] else
          ('Listo', const {'LISTO_PARA_RECOGER', 'LISTO'}),
        ('Entregado', const {'ENTREGADO'}),
      ];

  /// Índice del paso actual; `-1` si no hay avance registrado.
  static int currentStep(OrderTracking order) {
    final steps = stepsFor(order.modality);
    final status = order.status.toUpperCase();
    final direct = steps.indexWhere((s) => s.$2.contains(status));
    if (direct >= 0) return direct;
    // Cancelado u otro estado terminal: avance según el historial real.
    var reached = -1;
    for (var i = 0; i < steps.length; i++) {
      if (order.history.any((e) => steps[i].$2.contains(e.status))) {
        reached = i;
      }
    }
    return reached;
  }

  @override
  Widget build(BuildContext context) {
    final steps = stepsFor(order.modality);
    final status = order.status.toUpperCase();
    final cancelled = status == 'CANCELADO';
    final failed = status == 'ENTREGA_FALLIDA';
    final current = currentStep(order);
    final accent = OrderColors.accent(context);
    final idle = V5Colors.border(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    DateTime? timeFor(int i) => order.history
        .where((e) => steps[i].$2.contains(e.status))
        .map((e) => e.createdAt)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: current >= 0
              ? 'Progreso: ${steps[current].$1}, paso ${current + 1} de '
                  '${steps.length}'
              : 'Progreso sin iniciar',
          excludeSemantics: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < steps.length; i++)
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: 30,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: i == 0
                                      ? const SizedBox()
                                      : _Connector(
                                          active: i <= current,
                                          color: accent,
                                          idle: idle,
                                          reduce: reduce,
                                        ),
                                ),
                                const SizedBox(width: 24),
                                Expanded(
                                  child: i == steps.length - 1
                                      ? const SizedBox()
                                      : _Connector(
                                          active: i < current,
                                          color: accent,
                                          idle: idle,
                                          reduce: reduce,
                                        ),
                                ),
                              ],
                            ),
                            _StepDot(
                              done: i < current || (i == current && !failed),
                              current: i == current,
                              error: i == current && failed,
                              color: accent,
                              idle: idle,
                              reduce: reduce,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        steps[i].$1,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: V5Typography.caption.copyWith(
                          fontSize: 11,
                          color: i == current
                              ? V5Colors.textPrimary(context)
                              : V5Colors.textSecondary(context),
                          fontWeight:
                              i == current ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      if (timeFor(i) case final t?)
                        Text(
                          DateFormat('HH:mm', 'es_MX').format(t.toLocal()),
                          style: V5Typography.caption.copyWith(
                            fontSize: 10,
                            color: V5Colors.textSecondary(context),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (cancelled || failed) ...[
          const SizedBox(height: V5Spacing.md),
          Row(
            children: [
              StatusGlyph(
                color: OrderColors.error,
                icon: cancelled ? LucideIcons.x : LucideIcons.exclamationMark,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cancelled
                      ? 'El pedido se canceló y no continuará su proceso.'
                      : 'Hubo una incidencia en la entrega.',
                  style: V5Typography.caption.copyWith(
                    color: OrderColors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Connector extends StatelessWidget {
  const _Connector({
    required this.active,
    required this.color,
    required this.idle,
    required this.reduce,
  });

  final bool active;
  final Color color;
  final Color idle;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: idle),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: active ? 1 : 0),
            duration:
                reduce ? Duration.zero : const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: v,
              child: ColoredBox(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.done,
    required this.current,
    required this.error,
    required this.color,
    required this.idle,
    required this.reduce,
  });

  final bool done;
  final bool current;
  final bool error;
  final Color color;
  final Color idle;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final fill = error ? OrderColors.error : (done ? color : idle);
    final size = current ? 28.0 : 22.0;
    return AnimatedContainer(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 250),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: current
            ? Border.all(color: fill.withValues(alpha: 0.25), width: 3)
            : null,
      ),
      alignment: Alignment.center,
      child: done || error
          ? Icon(
              error ? LucideIcons.x : LucideIcons.check,
              size: 13,
              color: Colors.white,
            )
          : Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: V5Colors.textSecondary(context).withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
            ),
    );
  }
}

/// Modalidad (sucursal real o domicilio) y método/estado de pago.
class OrderDeliveryAndPayment extends ConsumerWidget {
  const OrderDeliveryAndPayment({super.key, required this.order});

  final OrderTracking order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = OrderColors.accent(context);
    final muted = V5Colors.textSecondary(context);
    final branch = ref
        .watch(branchesProvider)
        .valueOrNull
        ?.where((b) => b.id == order.branchId)
        .firstOrNull;
    final payment = paymentStatusVisual(order.paymentStatus);
    final deliveryDetail = order.modality.toUpperCase() == 'DOMICILIO'
        ? order.addressSummary
        : branch?.name;

    Widget row(IconData icon, String title, String? subtitle, Color? tone) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: V5Typography.body.copyWith(
                        color: V5Colors.textPrimary(context),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null && subtitle.trim().isNotEmpty)
                      Text(
                        subtitle,
                        style: V5Typography.caption.copyWith(
                          color: tone ?? muted,
                          fontWeight:
                              tone == null ? FontWeight.w400 : FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );

    return OrderSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          row(
            modalityIcon(order.modality),
            modalityLabel(order.modality),
            deliveryDetail,
            null,
          ),
          Divider(height: 1, color: V5Colors.border(context)),
          row(
            paymentMethodIcon(order.paymentMethod),
            paymentMethodLabel(order.paymentMethod),
            payment.label,
            payment.color,
          ),
        ],
      ),
    );
  }
}

/// Línea histórica del pedido: conserva nombre, cantidad e importe del pedido.
class OrderLineTile extends StatelessWidget {
  const OrderLineTile({super.key, required this.line});

  final PricedLine line;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          OrderProductThumb(productId: line.productId, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V5Typography.body.copyWith(
                    color: V5Colors.textPrimary(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Cantidad: ${line.quantity}',
                  style: V5Typography.caption.copyWith(
                    color: V5Colors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PriceText(
            money: line.amount,
            style: V5Typography.body.copyWith(
              color: V5Colors.textPrimary(context),
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Accesos compactos a ticket comercial y solicitud de factura.
class OrderDocumentActions extends StatelessWidget {
  const OrderDocumentActions({
    super.key,
    required this.order,
    required this.onTicket,
    required this.onInvoice,
  });

  final OrderTracking order;
  final VoidCallback? onTicket;
  final VoidCallback? onInvoice;

  @override
  Widget build(BuildContext context) {
    final billingStatus = order.billing?.status;
    final tiles = <Widget>[
      if (onTicket != null)
        _DocTile(
          icon: LucideIcons.receiptText,
          label: 'Ver ticket',
          onTap: onTicket!,
        ),
      if (onInvoice != null)
        _DocTile(
          icon: LucideIcons.fileText,
          label: 'Solicitar factura',
          onTap: onInvoice!,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tiles.isNotEmpty)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const SizedBox(width: V5Spacing.md),
                  Expanded(child: tiles[i]),
                ],
              ],
            ),
          ),
        if (billingStatus != null) ...[
          const SizedBox(height: V5Spacing.md),
          Row(
            children: [
              StatusGlyph(
                color: switch (billingStatus) {
                  'EMITIDA' => OrderColors.success,
                  'CANCELADA' => OrderColors.error,
                  _ => OrderColors.warning,
                },
                icon: switch (billingStatus) {
                  'EMITIDA' => LucideIcons.check,
                  'CANCELADA' => LucideIcons.x,
                  _ => LucideIcons.clock,
                },
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  switch (billingStatus) {
                    'EMITIDA' =>
                      'Factura emitida. Contacta a la repostería para obtener los archivos fiscales.',
                    'CANCELADA' => 'Solicitud de factura cancelada',
                    _ => 'Factura pendiente de emisión',
                  },
                  style: V5Typography.caption.copyWith(
                    color: V5Colors.textPrimary(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: accent, width: 1.2),
    );
    return Material(
      color: OrderColors.surface(context),
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: accent),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OrderTrackingSkeleton extends StatelessWidget {
  const OrderTrackingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(V5Spacing.lg),
      children: const [
        ShimmerBox(
          width: double.infinity,
          height: 170,
          borderRadius: BorderRadius.all(Radius.circular(22)),
        ),
        SizedBox(height: V5Spacing.xl),
        ShimmerBox(width: 160, height: 16),
        SizedBox(height: V5Spacing.md),
        ShimmerBox(width: double.infinity, height: 44),
        SizedBox(height: V5Spacing.xl),
        ShimmerBox(
          width: double.infinity,
          height: 120,
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
        SizedBox(height: V5Spacing.xl),
        ShimmerBox(
          width: double.infinity,
          height: 200,
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ],
    );
  }
}
