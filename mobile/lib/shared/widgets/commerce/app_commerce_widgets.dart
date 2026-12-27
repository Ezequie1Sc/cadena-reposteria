import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/app_durations.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_shadows.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme_extensions.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/utils/money.dart';
import '../feedback/app_toast.dart';

/// Importe monetario unificado V5: formato es-MX con dos decimales y el
/// código «MXN» en un tamaño menor que el importe (ej. «$1,280.00 MXN»).
class PriceText extends StatelessWidget {
  const PriceText({
    super.key,
    required this.money,
    @Deprecated('MXN se muestra siempre.') this.includeCurrencyCode = true,
    this.style,
    this.currencyStyle,
    this.prefix = '',
    this.maxLines,
    this.textAlign,
  });

  final Money money;
  final bool includeCurrencyCode;
  final TextStyle? style;

  /// Estilo de «MXN»; por defecto 60 % del tamaño del importe.
  final TextStyle? currencyStyle;

  /// Texto antepuesto al importe (p. ej. «-» para descuentos).
  final String prefix;
  final int? maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.titleMedium!;
    final size = base.fontSize ?? 16;
    final color = base.color ?? DefaultTextStyle.of(context).style.color;
    final code = currencyStyle ??
        base.copyWith(
          fontSize: (size * 0.6).clamp(10.0, 16.0),
          fontWeight: FontWeight.w600,
          color: color?.withValues(alpha: 0.72),
          letterSpacing: 0.2,
        );
    final amount = '$prefix${money.format()}';
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: amount, style: base),
          TextSpan(text: ' MXN', style: code),
        ],
      ),
      maxLines: maxLines,
      textAlign: textAlign,
      semanticsLabel: '$amount pesos mexicanos',
    );
  }
}

class StockIndicator extends StatelessWidget {
  const StockIndicator({super.key, required this.availableStock});

  final int availableStock;

  @override
  Widget build(BuildContext context) {
    final inStock = availableStock > 0;
    final color =
        inStock ? context.dulce.success : Theme.of(context).colorScheme.error;
    final label = inStock ? 'Disponible ($availableStock)' : 'Agotado';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.borderPill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6.5,
            height: 6.5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  letterSpacing: 0.2,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.borderPill,
      ),
      child: Text(
        label,
        maxLines: 2,
        softWrap: true,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              letterSpacing: 0.2,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final ext = context.dulce;
    final cs = Theme.of(context).colorScheme;
    final (label, color) = switch (status.toUpperCase()) {
      'RECIBIDO' || 'PENDIENTE' => ('Pedido recibido', ext.warning),
      'CONFIRMADO' => ('Confirmado', ext.info),
      'PREPARANDO' => ('En preparación', ext.warning),
      'LISTO_PARA_RECOGER' || 'LISTO' => ('Listo para recoger', ext.success),
      'LISTO_PARA_ENVIO' => ('Listo para envío', ext.info),
      'EN_CAMINO' => ('En camino', ext.info),
      'ENTREGADO' => ('Entregado', ext.success),
      'ENTREGA_FALLIDA' => ('Incidencia de entrega', cs.error),
      'CANCELADO' => ('Cancelado', cs.error),
      _ => ('Estado por confirmar', ext.textSecondary),
    };
    return _StatusPill(label: label, color: color);
  }
}

class PaymentStatusBadge extends StatelessWidget {
  const PaymentStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final ext = context.dulce;
    final cs = Theme.of(context).colorScheme;
    final (label, color) = switch (status.toUpperCase()) {
      'SIN_PAGO' => ('Por pagar', ext.warning),
      'PENDIENTE' => ('Pago pendiente', ext.warning),
      'APROBADO' || 'PAGADO' => ('Pago confirmado', ext.success),
      'RECHAZADO' => ('Pago rechazado', cs.error),
      'CANCELADO' => ('Pago cancelado', cs.error),
      'REEMBOLSADO' => ('Reembolsado', ext.info),
      'VENCIDO' => ('Reserva vencida', cs.error),
      'EN_PROCESO' => ('Pago en proceso', ext.info),
      _ => ('Pago por verificar', ext.textSecondary),
    };
    return _StatusPill(label: label, color: color);
  }
}

class DeliveryStatusBadge extends StatelessWidget {
  const DeliveryStatusBadge({super.key, required this.modality});

  final String modality;

  @override
  Widget build(BuildContext context) {
    final isDelivery = modality.toUpperCase() == 'DOMICILIO';
    return _StatusPill(
      label: isDelivery
          ? 'Entrega a domicilio'
          : modality == 'RECOGIDA'
              ? 'Recoger en sucursal'
              : 'Entrega por confirmar',
      color: Theme.of(context).colorScheme.primary,
    );
  }
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({
    super.key,
    required this.isFavorite,
    required this.onToggle,
  });

  final bool isFavorite;
  final Future<void> Function() onToggle;

  @override
  Widget build(BuildContext context) {
    final color = isFavorite
        ? Theme.of(context).colorScheme.primary
        : context.dulce.textSecondary;
    return IconButton(
      isSelected: isFavorite,
      padding: EdgeInsets.zero,
      tooltip: isFavorite ? 'Quitar de favoritos' : 'Agregar a favoritos',
      onPressed: () async {
        try {
          await onToggle();
          await HapticFeedback.selectionClick();
        } catch (_) {
          if (context.mounted) {
            AppToast.error(
              context,
              'No se guardó el favorito',
              'Intenta de nuevo.',
            );
          }
        }
      },
      icon: AnimatedSwitcher(
        duration: AppDurations.resolve(context, AppDurations.micro),
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: Icon(
          isFavorite ? Icons.favorite_rounded : LucideIcons.heart,
          key: ValueKey(isFavorite),
          size: 18,
          color: color,
        ),
      ),
    );
  }
}

class DeliveryMethodSelector extends StatelessWidget {
  const DeliveryMethodSelector({
    super.key,
    required this.selectedModality,
    required this.onSelect,
  });

  final String selectedModality;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ModeTile(
            icon: LucideIcons.store,
            title: 'Recoger en sucursal',
            selected: selectedModality == 'RECOGIDA',
            onTap: () => onSelect('RECOGIDA'),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _ModeTile(
            icon: LucideIcons.truck,
            title: 'Entrega a domicilio',
            selected: selectedModality == 'DOMICILIO',
            onTap: () => onSelect('DOMICILIO'),
          ),
        ),
      ],
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: AppDurations.resolve(context, AppDurations.micro),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selected ? cs.primary : cs.surface,
        borderRadius: AppRadius.borderXl,
        border: Border.all(
          color: selected ? cs.primary : context.dulce.border,
          width: selected ? 1.5 : 1,
        ),
        boxShadow: selected && !isDark
            ? AppShadows.primaryButton
            : (isDark ? AppShadows.cardDark : AppShadows.cardLight),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.borderXl,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            child: Column(
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: selected ? cs.onPrimary : cs.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: selected ? cs.onPrimary : cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CheckoutSummary extends StatelessWidget {
  const CheckoutSummary({
    super.key,
    required this.subtotal,
    required this.shipping,
    required this.discount,
    required this.total,
    this.shippingLabel = 'Envío',
    this.showTotal = true,
  });

  final Money subtotal;
  final Money shipping;
  final Money discount;
  final Money total;
  final String shippingLabel;
  final bool showTotal;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _RowLine(label: 'Subtotal', money: subtotal),
        if (discount.isPositive) ...[
          const SizedBox(height: AppSpacing.sm),
          _RowLine(label: 'Descuento', money: discount, prefix: '-'),
        ],
        const SizedBox(height: AppSpacing.sm),
        _RowLine(
          label: shippingLabel,
          money: shipping.isZero ? null : shipping,
          value: 'Gratis',
        ),
        if (showTotal) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Divider(),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            children: [
              Text('Total', style: Theme.of(context).textTheme.titleMedium),
              PriceText(
                money: total,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _RowLine extends StatelessWidget {
  const _RowLine({
    required this.label,
    this.money,
    this.value = '',
    this.prefix = '',
  });
  final String label;
  final Money? money;
  final String value;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      spacing: AppSpacing.sm,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.dulce.textSecondary,
              ),
        ),
        if (money != null)
          PriceText(
            money: money!,
            prefix: prefix,
            style: Theme.of(context).textTheme.titleSmall,
          )
        else
          Text(value, style: Theme.of(context).textTheme.titleSmall),
      ],
    );
  }
}

class QuoteExpirationIndicator extends StatelessWidget {
  const QuoteExpirationIndicator({super.key, required this.expiresAt});

  final DateTime expiresAt;

  @override
  Widget build(BuildContext context) {
    final expired = DateTime.now().toUtc().isAfter(expiresAt.toUtc());
    final color =
        expired ? Theme.of(context).colorScheme.error : context.dulce.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: AppRadius.borderLg,
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.clock, size: 16, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              expired
                  ? 'Esta cotización venció. Actualízala antes de confirmar.'
                  : 'Cotización vigente hasta ${AppDateFormatters.timeOnly(expiresAt)}. No reserva inventario hasta confirmar.',
              style:
                  Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class OrderTimelineStep {
  const OrderTimelineStep({required this.status, required this.timestamp});
  final String status;
  final DateTime timestamp;
}

class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.steps});

  final List<OrderTimelineStep> steps;

  static IconData _iconForStatus(String status) {
    return switch (status.toUpperCase()) {
      'RECIBIDO' || 'PENDIENTE' => LucideIcons.receipt,
      'CONFIRMADO' => LucideIcons.check,
      'PREPARANDO' => LucideIcons.chefHat,
      'LISTO' || 'LISTO_PARA_RECOGER' => LucideIcons.shoppingBag,
      'LISTO_PARA_ENVIO' || 'EN_CAMINO' => LucideIcons.truck,
      'ENTREGADO' => LucideIcons.packageCheck,
      'CANCELADO' || 'ENTREGA_FALLIDA' => LucideIcons.x,
      _ => LucideIcons.clock,
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (steps.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Text(
          'Aún no hay eventos registrados para este pedido.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }

    return Column(
      children: List.generate(steps.length, (i) {
        final step = steps[i];
        final isLast = i == steps.length - 1;
        final isCancelled = step.status.toUpperCase() == 'CANCELADO' ||
            step.status.toUpperCase() == 'ENTREGA_FALLIDA';
        final nodeColor = isCancelled
            ? cs.error
            : (isLast ? cs.primary : context.dulce.caramelAccent);

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: isLast
                          ? nodeColor
                          : nodeColor.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _iconForStatus(step.status),
                      size: 13,
                      color: isLast ? Colors.white : nodeColor,
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        color: context.dulce.border,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OrderStatusBadge(status: step.status),
                      const SizedBox(height: 4),
                      Text(
                        AppDateFormatters.shortDateTime(step.timestamp),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.dulce.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
