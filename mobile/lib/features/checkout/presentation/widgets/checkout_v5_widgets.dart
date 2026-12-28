import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/commerce/animated_price_text.dart';
import '../../../addresses/presentation/screens/addresses_screen.dart';
import '../../../orders/presentation/widgets/orders_ui.dart';

/// Stepper horizontal Entrega → Pago → Confirmación con progreso animado.
class CheckoutStepper extends StatelessWidget {
  const CheckoutStepper({super.key, required this.current});
  final int current;

  static const labels = ['Entrega', 'Pago', 'Confirmación'];

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    final idle = V5Colors.border(context);
    final duration = V5Motion.resolve(context, V5Motion.medium);
    return Semantics(
      label: 'Paso ${current + 1} de 3: ${labels[current]}',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 3; i++) ...[
              SizedBox(
                width: 84,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      curve: V5Motion.standard,
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= current ? accent : idle,
                      ),
                      child: AnimatedSwitcher(
                        duration: duration,
                        transitionBuilder: (child, a) =>
                            ScaleTransition(scale: a, child: child),
                        child: i < current
                            ? const Icon(
                                LucideIcons.check,
                                key: ValueKey('done'),
                                size: 15,
                                color: Colors.white,
                              )
                            : Text(
                                '${i + 1}',
                                key: ValueKey('n$i'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: i <= current
                                      ? Colors.white
                                      : V5Colors.textSecondary(context),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V5Typography.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight:
                            i == current ? FontWeight.w700 : FontWeight.w500,
                        color: i <= current
                            ? accent
                            : V5Colors.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (i < 2)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 13),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: Stack(
                        children: [
                          Container(height: 2, color: idle),
                          AnimatedFractionallySizedBox(
                            duration: duration,
                            curve: V5Motion.standard,
                            widthFactor: i < current ? 1 : 0,
                            child: Container(height: 2, color: accent),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opción compacta seleccionable (modalidad de entrega, sucursal…).
class CheckoutOptionTile extends StatelessWidget {
  const CheckoutOptionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: V5Motion.resolve(context, V5Motion.fast),
        curve: V5Motion.standard,
        decoration: BoxDecoration(
          color: selected
              ? Color.alphaBlend(
                  accent.withValues(alpha: 0.08),
                  OrderColors.surface(context),
                )
              : OrderColors.surface(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? accent : Colors.transparent,
            width: 1.4,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(icon, size: 19, color: accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: V5Typography.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: V5Colors.textPrimary(context),
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            style: V5Typography.caption.copyWith(
                              color: V5Colors.textSecondary(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SelectionDot(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Encabezado de sección en mayúsculas discretas.
class CheckoutLabel extends StatelessWidget {
  const CheckoutLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: V5Spacing.sm),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: V5Typography.body.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: V5Colors.textPrimary(context),
            ),
          ),
        ),
      );
}

/// Fila «concepto · importe» de los totales, con importe animado.
class CheckoutAmountRow extends StatelessWidget {
  const CheckoutAmountRow({
    super.key,
    required this.label,
    this.money,
    this.text,
    this.textColor,
    this.prefix = '',
    this.emphasized = false,
  });

  final String label;
  final Money? money;
  final String? text;
  final Color? textColor;
  final String prefix;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final fg = V5Colors.textPrimary(context);
    final style = V5Typography.body.copyWith(
      color: fg,
      fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
      fontSize: emphasized ? 20 : 15,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            label,
            style: V5Typography.body.copyWith(
              color: emphasized ? fg : V5Colors.textSecondary(context),
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w400,
              fontSize: emphasized ? 18 : 15,
            ),
          ),
          if (money != null)
            AnimatedPriceText(
              money: money!,
              prefix: prefix,
              style: emphasized
                  ? style.copyWith(color: OrderColors.accent(context))
                  : style,
            )
          else
            Text(
              text ?? '',
              style: style.copyWith(
                color: textColor ?? V5Colors.textSecondary(context),
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}
