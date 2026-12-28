import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/feedback/staging_environment_banner.dart';

/// Confirmación de compra con pago APROBADO por el backend.
///
/// Solo debe construirse cuando `FinancialState.approved`: los estados
/// pendientes, rechazados o inciertos usan sus propias pantallas.
///
/// Animación (≈2.5 s, una sola vez por confirmación): aparece el check, un
/// círculo verde se expande desde el icono hasta cubrir toda la pantalla, se
/// mantiene un instante y se desvanece hasta recuperar el crema. La tarjeta
/// permanece blanca y el botón principal borgoña; los textos exteriores se
/// aclaran mientras dura la iluminación. Con movimiento reducido no hay
/// expansión.
class PurchaseSuccessView extends StatefulWidget {
  const PurchaseSuccessView({
    super.key,
    required this.orderReference,
    required this.total,
    required this.onViewOrder,
    required this.onHome,
  });

  final String? orderReference;
  final Money? total;
  final VoidCallback? onViewOrder;
  final VoidCallback onHome;

  static const green = Color(0xFF37845A);
  static const cream = V5Colors.homeCream;
  static const totalDuration = Duration(milliseconds: 2500);

  @override
  State<PurchaseSuccessView> createState() => _PurchaseSuccessViewState();
}

class _PurchaseSuccessViewState extends State<PurchaseSuccessView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: PurchaseSuccessView.totalDuration,
  );
  final _iconKey = GlobalKey();
  final _stackKey = GlobalKey();
  Offset? _origin;
  bool _started = false;

  late final Animation<double> _check = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 0.18, curve: Curves.easeOutBack),
  );
  late final Animation<double> _expand = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.14, 0.48, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.66, 1, curve: Curves.easeInOutSine),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (V5Motion.reduceMotion(context)) {
      _c.value = 1;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measure();
      unawaited(HapticFeedback.mediumImpact());
      unawaited(_c.forward());
    });
  }

  void _measure() {
    final icon = _iconKey.currentContext?.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (icon == null || stack == null || !icon.hasSize) return;
    final center = icon.localToGlobal(
      icon.size.center(Offset.zero),
      ancestor: stack,
    );
    setState(() => _origin = center);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Intensidad de la iluminación: 0 crema, 1 verde total.
  double get _glow => (_expand.value * (1 - _fade.value)).clamp(0, 1);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: PurchaseSuccessView.cream,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final glow = _glow;
          final origin = _origin ?? Offset(mq.width / 2, mq.height * 0.3);
          final maxRadius = math.sqrt(
                math.pow(math.max(origin.dx, mq.width - origin.dx), 2) +
                    math.pow(math.max(origin.dy, mq.height - origin.dy), 2),
              ) +
              8;
          final textMain = Color.lerp(
            V5Colors.lightTextPrimary,
            Colors.white,
            glow,
          )!;
          final textSoft = Color.lerp(
            V5Colors.lightTextSecondary,
            Colors.white.withValues(alpha: 0.9),
            glow,
          )!;
          return Stack(
            key: _stackKey,
            children: [
              // Iluminación verde: cubre toda la pantalla, incluidas las
              // zonas de estado y navegación.
              if (_expand.value > 0 && _fade.value < 1)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _GlowPainter(
                        origin: origin,
                        radius: maxRadius * _expand.value,
                        opacity: 1 - _fade.value,
                      ),
                    ),
                  ),
                ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Opacity(
                            opacity: 1 - glow,
                            child: const StagingEnvironmentBanner(
                              isFinancialFlow: true,
                              compact: true,
                            ),
                          ),
                          const SizedBox(height: 28),
                          Center(
                            child: Transform.scale(
                              scale: 0.4 + 0.6 * _check.value,
                              child: Opacity(
                                opacity: _check.value.clamp(0, 1),
                                child: _CheckBadge(key: _iconKey, glow: glow),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          Semantics(
                            header: true,
                            liveRegion: true,
                            child: Text(
                              '¡Pedido confirmado!',
                              textAlign: TextAlign.center,
                              style: V5Typography.body.copyWith(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: textMain,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Gracias por elegir DulceGestión',
                            textAlign: TextAlign.center,
                            style: V5Typography.body.copyWith(color: textSoft),
                          ),
                          const SizedBox(height: 24),
                          _SummaryCard(
                            reference: widget.orderReference,
                            total: widget.total,
                          ),
                          const SizedBox(height: 20),
                          if (widget.onViewOrder != null)
                            V5PrimaryButton(
                              label: 'Ver mi pedido',
                              onPressed: widget.onViewOrder,
                            ),
                          const SizedBox(height: 6),
                          TextButton(
                            onPressed: widget.onHome,
                            style: TextButton.styleFrom(
                              foregroundColor: textSoft,
                              minimumSize: const Size.fromHeight(46),
                            ),
                            child: const Text('Volver al inicio'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter({
    required this.origin,
    required this.radius,
    required this.opacity,
  });
  final Offset origin;
  final double radius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      origin,
      radius,
      Paint()
        ..color =
            PurchaseSuccessView.green.withValues(alpha: opacity.clamp(0, 1)),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.radius != radius || old.opacity != opacity || old.origin != origin;
}

class _CheckBadge extends StatelessWidget {
  const _CheckBadge({super.key, required this.glow});
  final double glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 104,
      height: 104,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.lerp(
          PurchaseSuccessView.green.withValues(alpha: 0.14),
          Colors.white.withValues(alpha: 0.22),
          glow,
        ),
      ),
      child: const DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: PurchaseSuccessView.green,
        ),
        child: Icon(LucideIcons.check, size: 44, color: Colors.white),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.reference, required this.total});
  final String? reference;
  final Money? total;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: V5Typography.body.copyWith(
                    color: V5Colors.lightTextSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FittedBox(fit: BoxFit.scaleDown, child: value),
                ),
              ),
            ],
          ),
        );
    const divider = Divider(height: 1, color: Color(0xFFF0EBE4));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        child: Column(
          children: [
            if (reference != null) ...[
              row(
                'Número de pedido',
                Text(
                  reference!.startsWith('#') ? reference! : '#$reference',
                  style: V5Typography.body.copyWith(
                    fontWeight: FontWeight.w800,
                    color: V5Colors.lightTextPrimary,
                  ),
                ),
              ),
              divider,
            ],
            if (total != null) ...[
              row(
                'Total pagado',
                PriceText(
                  money: total!,
                  style: V5Typography.body.copyWith(
                    fontWeight: FontWeight.w800,
                    color: V5Colors.burgundy,
                  ),
                ),
              ),
              divider,
            ],
            row(
              'Estado del pago',
              Text(
                'Aprobado',
                style: V5Typography.body.copyWith(
                  fontWeight: FontWeight.w700,
                  color: PurchaseSuccessView.green,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
