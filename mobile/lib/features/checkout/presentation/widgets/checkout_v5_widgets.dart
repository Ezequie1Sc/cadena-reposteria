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

/// Botón de pago que se transforma mientras se procesa la compra.
///
/// Reposo: píldora borgoña de ancho completo con el importe. Al procesar, el
/// texto se desvanece, el botón se contrae hacia el centro hasta una cápsula
/// borgoña suave (≈380 ms) y dentro aparecen dos puntos blancos con efecto gusano. No
/// muestra texto de estado, spinners ni éxito: el resultado lo presenta la
/// pantalla de confirmación solo cuando el backend aprueba el pago.
class MorphingPayButton extends StatefulWidget {
  const MorphingPayButton({
    super.key,
    required this.label,
    required this.processing,
    required this.onPressed,
  });

  final String label;
  final bool processing;
  final VoidCallback? onPressed;

  static const Duration contractDuration = Duration(milliseconds: 380);
  static const double height = 54;
  static const double capsuleWidth = 84;
  static const Color processingColor = Color(0xFFB87B85);

  @override
  State<MorphingPayButton> createState() => _MorphingPayButtonState();
}

class _MorphingPayButtonState extends State<MorphingPayButton>
    with TickerProviderStateMixin {
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: MorphingPayButton.contractDuration,
    value: widget.processing ? 1 : 0,
  );
  late final AnimationController _worm = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _morph.addStatusListener(_syncWorm);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWorm(_morph.status);
  }

  @override
  void didUpdateWidget(MorphingPayButton old) {
    super.didUpdateWidget(old);
    if (old.processing == widget.processing) return;
    if (V5Motion.reduceMotion(context)) {
      _morph.value = widget.processing ? 1 : 0;
      _syncWorm(_morph.status);
    } else if (widget.processing) {
      _morph.forward();
    } else {
      _morph.reverse();
    }
  }

  void _syncWorm(AnimationStatus _) {
    if (!mounted) return;
    final show = widget.processing && _morph.value >= 0.999;
    if (show && !V5Motion.reduceMotion(context)) {
      if (!_worm.isAnimating) _worm.repeat(reverse: true);
    } else {
      _worm.stop();
    }
  }

  @override
  void dispose() {
    _morph
      ..removeStatusListener(_syncWorm)
      ..dispose();
    _worm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.processing;
    final contract = CurvedAnimation(
      parent: _morph,
      curve: const Interval(0.12, 1, curve: Curves.easeInOutCubic),
      reverseCurve: Curves.easeOutCubic,
    );
    final fade = CurvedAnimation(
      parent: _morph,
      curve: const Interval(0, 0.35, curve: Curves.easeOut),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.processing ? 'Procesando pago' : widget.label,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final full = constraints.maxWidth;
          return SizedBox(
            height: MorphingPayButton.height,
            width: full,
            child: AnimatedBuilder(
              animation: _morph,
              builder: (context, _) {
                final t = contract.value;
                final width = full -
                    (full - MorphingPayButton.capsuleWidth) * t.clamp(0, 1);
                final color = Color.lerp(
                  enabled || widget.processing
                      ? V5Colors.burgundy
                      : V5Colors.burgundy.withValues(alpha: 0.65),
                  MorphingPayButton.processingColor,
                  t.clamp(0, 1),
                )!;
                final showWorm = widget.processing && _morph.value >= 0.999;
                return Center(
                  child: V5Pressable(
                    enabled: enabled,
                    child: Material(
                      color: color,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const ValueKey('morphing-pay-button'),
                        onTap: enabled ? widget.onPressed : null,
                        child: SizedBox(
                          width: width,
                          height: MorphingPayButton.height,
                          child: Center(
                            child: showWorm
                                ? _WormDots(animation: _worm)
                                : Opacity(
                                    opacity: 1 - fade.value,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      child: Text(
                                        widget.label,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.fade,
                                        style: V5Typography.buttonLabel
                                            .copyWith(color: V5Colors.white),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Dos puntos blancos que se persiguen y se estiran (efecto gusano).
class _WormDots extends StatelessWidget {
  const _WormDots({required this.animation});
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const ValueKey('morphing-pay-worm'),
        width: 40,
        height: 10,
        child: CustomPaint(painter: _WormPainter(animation)),
      );
}

class _WormPainter extends CustomPainter {
  _WormPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    final travel = size.width - size.height;
    final p = animation.value;
    final lead = Curves.easeInOutCubic.transform(p);
    final tail =
        Curves.easeInOutCubic.transform(((p - 0.18) / 0.82).clamp(0.0, 1.0));
    final a = r + travel * (lead < tail ? lead : tail);
    final b = r + travel * (lead < tail ? tail : lead);
    final white = Paint()..color = V5Colors.white;
    canvas
      ..drawLine(
        Offset(a, r),
        Offset(b, r),
        Paint()
          ..color = V5Colors.white.withValues(alpha: 0.55)
          ..strokeWidth = size.height * 0.55
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(Offset(r + travel * lead, r), r, white)
      ..drawCircle(Offset(r + travel * tail, r), r, white);
  }

  @override
  bool shouldRepaint(_WormPainter old) => false;
}
