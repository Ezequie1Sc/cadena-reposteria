import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';

/// Colores semánticos de la Fase 4 (pedidos, pagos y comprobantes).
abstract final class OrderColors {
  static const Color success = Color(0xFF37845A);
  static const Color warning = Color(0xFFC98A1E);
  static const Color error = Color(0xFFD0454C);
  static const Color info = Color(0xFF857575);

  static Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1C1719)
          : V5Colors.white;

  static Color background(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Theme.of(context).scaffoldBackgroundColor
          : V5Colors.homeCream;

  static Color accent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFE5A3AE)
          : V5Colors.burgundy;
}

/// Presentación de un estado real del pedido (los admitidos por FastAPI).
typedef OrderStatusVisual = ({
  String label,
  String description,
  Color color,
  IconData icon,
});

OrderStatusVisual orderStatusVisual(String status, {String modality = ''}) {
  final delivery = modality.toUpperCase() == 'DOMICILIO';
  return switch (status.toUpperCase()) {
    'RECIBIDO' || 'PENDIENTE' => (
        label: 'Pedido recibido',
        description: 'La sucursal revisará tu pedido en breve.',
        color: OrderColors.warning,
        icon: LucideIcons.inbox,
      ),
    'CONFIRMADO' => (
        label: 'Pedido confirmado',
        description: 'Tu pedido ha sido confirmado por la sucursal.',
        color: OrderColors.success,
        icon: LucideIcons.packageCheck,
      ),
    'PREPARANDO' => (
        label: 'En preparación',
        description: 'Estamos preparando tus productos con cuidado.',
        color: OrderColors.warning,
        icon: LucideIcons.chefHat,
      ),
    'LISTO_PARA_RECOGER' || 'LISTO' => (
        label: 'Listo para recoger',
        description: 'Ya puedes pasar por tu pedido a la sucursal.',
        color: OrderColors.success,
        icon: LucideIcons.shoppingBag,
      ),
    'LISTO_PARA_ENVIO' => (
        label: 'Listo para envío',
        description: 'Tu pedido está listo para salir a entrega.',
        color: OrderColors.success,
        icon: LucideIcons.package,
      ),
    'EN_CAMINO' => (
        label: 'En camino',
        description: 'Tu pedido va en camino a tu domicilio.',
        color: OrderColors.success,
        icon: LucideIcons.truck,
      ),
    'ENTREGADO' => (
        label: 'Entregado',
        description: delivery
            ? 'Tu pedido fue entregado en tu domicilio.'
            : 'Recogiste tu pedido en la sucursal.',
        color: OrderColors.success,
        icon: LucideIcons.circleCheck,
      ),
    'ENTREGA_FALLIDA' => (
        label: 'Incidencia de entrega',
        description: 'No fue posible entregar tu pedido. La sucursal te '
            'contactará.',
        color: OrderColors.error,
        icon: LucideIcons.triangleAlert,
      ),
    'CANCELADO' => (
        label: 'Pedido cancelado',
        description: 'Este pedido fue cancelado.',
        color: OrderColors.error,
        icon: LucideIcons.circleX,
      ),
    _ => (
        label: 'Estado por confirmar',
        description: 'Actualiza para consultar el estado más reciente.',
        color: OrderColors.info,
        icon: LucideIcons.clock,
      ),
  };
}

/// Texto y color del estado de pago real.
({String label, Color color}) paymentStatusVisual(String status) {
  return switch (status.toUpperCase()) {
    'APROBADO' || 'PAGADO' => (
        label: 'Pago confirmado',
        color: OrderColors.success
      ),
    'SIN_PAGO' => (label: 'Por pagar', color: OrderColors.warning),
    'PENDIENTE' => (label: 'Pago pendiente', color: OrderColors.warning),
    'EN_PROCESO' => (label: 'Pago en proceso', color: OrderColors.warning),
    'RECHAZADO' => (label: 'Pago rechazado', color: OrderColors.error),
    'CANCELADO' => (label: 'Pago cancelado', color: OrderColors.error),
    'REEMBOLSADO' => (label: 'Reembolsado', color: OrderColors.info),
    'VENCIDO' => (label: 'Reserva vencida', color: OrderColors.error),
    _ => (label: 'Pago por verificar', color: OrderColors.info),
  };
}

String paymentMethodLabel(String method) => switch (method) {
      'MERCADO_PAGO' => 'Mercado Pago',
      'CONTRA_ENTREGA' => 'Efectivo al recibir',
      'SPEI' => 'Transferencia SPEI',
      _ => 'Método por confirmar',
    };

IconData paymentMethodIcon(String method) => switch (method) {
      'MERCADO_PAGO' => LucideIcons.creditCard,
      'SPEI' => LucideIcons.landmark,
      'CONTRA_ENTREGA' => LucideIcons.banknote,
      _ => LucideIcons.wallet,
    };

String modalityLabel(String modality) => switch (modality.toUpperCase()) {
      'DOMICILIO' => 'Envío a domicilio',
      'RECOGIDA' => 'Recoger en sucursal',
      _ => 'Modalidad por confirmar',
    };

IconData modalityIcon(String modality) => modality.toUpperCase() == 'DOMICILIO'
    ? LucideIcons.truck
    : LucideIcons.store;

/// Punto circular semántico discreto.
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color, this.size = 7});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

/// Círculo sólido semántico con icono blanco centrado.
class StatusGlyph extends StatelessWidget {
  const StatusGlyph({
    super.key,
    required this.color,
    required this.icon,
    this.size = 19,
  });

  final Color color;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(icon, size: size * 0.6, color: V5Colors.white),
      );
}

/// Estado del pedido: círculo sólido semántico con icono blanco y etiqueta
/// corta en el mismo color, sin cápsula, borde ni sombra.
class OrderStatusMark extends StatelessWidget {
  const OrderStatusMark({super.key, required this.status, this.size = 19});

  final String status;
  final double size;

  /// Icono blanco dentro del círculo para cada estado real.
  static IconData iconFor(String status) => switch (status.toUpperCase()) {
        'CONFIRMADO' || 'ENTREGADO' => LucideIcons.check,
        'RECIBIDO' || 'PENDIENTE' => LucideIcons.clock,
        'PREPARANDO' => LucideIcons.chefHat,
        'LISTO_PARA_RECOGER' || 'LISTO' => LucideIcons.shoppingBag,
        'LISTO_PARA_ENVIO' => LucideIcons.package,
        'EN_CAMINO' => LucideIcons.truck,
        'ENTREGA_FALLIDA' => LucideIcons.exclamationMark,
        'CANCELADO' => LucideIcons.x,
        _ => LucideIcons.clock,
      };

  /// Etiqueta corta: «Pedido confirmado» → «Confirmado».
  static String shortLabel(String label) {
    final short = label.startsWith('Pedido ') ? label.substring(7) : label;
    return short.isEmpty ? label : short[0].toUpperCase() + short.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final visual = orderStatusVisual(status);
    final label = shortLabel(visual.label);
    return Semantics(
      label: 'Estado: $label',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusGlyph(
            key: const ValueKey('order-status-mark'),
            color: visual.color,
            icon: iconFor(status),
            size: size,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: V5Typography.caption.copyWith(
                color: visual.color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Encabezado minimalista: regresar + título + acciones opcionales.
class OrdersTopBar extends StatelessWidget implements PreferredSizeWidget {
  const OrdersTopBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.showBack = true,
  });

  final String title;
  final List<Widget> actions;
  final bool showBack;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final fg = V5Colors.textPrimary(context);
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            const SizedBox(width: 4),
            if (showBack)
              IconButton(
                tooltip: 'Regresar',
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(AppRoutes.orders);
                  }
                },
                icon: Icon(
                  LucideIcons.arrowLeft,
                  size: 20,
                  color: OrderColors.accent(context),
                ),
              )
            else
              const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V5Typography.body.copyWith(
                    color: fg,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            ...actions,
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

/// Separador discontinuo estilo recibo.
class DashedDivider extends StatelessWidget {
  const DashedDivider({
    super.key,
    this.color = const Color(0xFFDCD6D7),
    this.dash = 5,
    this.gap = 4,
    this.thickness = 1,
  });

  final Color color;
  final double dash;
  final double gap;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final count = (box.maxWidth / (dash + gap)).floor().clamp(1, 400);
        return SizedBox(
          height: thickness,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              count,
              (_) => SizedBox(
                width: dash,
                height: thickness,
                child: ColoredBox(color: color),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Fotografía del producto desde el catálogo real de la sucursal; los
/// productos históricos que ya no están en catálogo muestran el respaldo de
/// marca de [AppNetworkImage].
class OrderProductThumb extends ConsumerWidget {
  const OrderProductThumb({
    super.key,
    required this.productId,
    this.size = 56,
    this.radius = 12,
  });

  final int productId;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(
      branchCatalogProvider.select(
        (async) => async.valueOrNull
            ?.where((p) => p.id == productId)
            .firstOrNull
            ?.imageUrl,
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: AppNetworkImage(
        imageUrl: url,
        borderRadius: BorderRadius.circular(radius),
        memCacheWidth: (size * 3).round(),
      ),
    );
  }
}

/// Tarjeta blanca V5 de la fase de pedidos.
class OrderSurface extends StatelessWidget {
  const OrderSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(V5Spacing.lg),
    this.radius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: OrderColors.surface(context),
        borderRadius: BorderRadius.circular(radius),
        border: dark ? Border.all(color: V5Colors.border(context)) : null,
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Skeleton genérico de tarjetas para la fase de pedidos.
class OrdersSkeletonList extends StatelessWidget {
  const OrdersSkeletonList({super.key, this.count = 3, this.height = 190});

  final int count;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(V5Spacing.lg),
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: V5Spacing.md),
      itemBuilder: (_, __) => OrderSurface(
        child: SizedBox(
          height: height - 40,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerBox(width: 120, height: 12),
              SizedBox(height: 14),
              Row(
                children: [
                  ShimmerBox(
                    width: 64,
                    height: 64,
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerBox(width: 150, height: 14),
                        SizedBox(height: 8),
                        ShimmerBox(width: 90, height: 11),
                        SizedBox(height: 8),
                        ShimmerBox(width: 100, height: 16),
                      ],
                    ),
                  ),
                ],
              ),
              Spacer(),
              ShimmerBox(
                width: double.infinity,
                height: 40,
                borderRadius: BorderRadius.all(Radius.circular(14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
