import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme_extensions.dart';
import '../data/commercial_payment.dart';

class PaymentDots extends StatefulWidget {
  const PaymentDots({super.key});
  @override
  State<PaymentDots> createState() => _PaymentDotsState();
}

class _PaymentDotsState extends State<PaymentDots>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      animation.stop();
    } else {
      animation.repeat();
    }
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: animation,
      builder: (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (index) {
          final phase = (animation.value - index / 5) * 2 * math.pi;
          final strength = MediaQuery.disableAnimationsOf(context)
              ? 1.0
              : 0.42 +
                  0.58 *
                      math.pow(
                        math.max(0, math.sin(phase)),
                        2,
                      );
          return Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.onPrimary.withValues(alpha: strength.toDouble()),
            ),
          );
        }),
      ),
    );
  }
}

/// Experiencia visual transaccional de pagos (sin mascota).
/// Presenta iconografía fintech moderna, anillos concéntricos animados en verificación
/// y animación de expansión circular verde con check progresivo únicamente cuando el
/// backend confirma `APROBADO`.
class PaymentVisual extends StatefulWidget {
  const PaymentVisual({
    super.key,
    required this.state,
    required this.title,
    required this.message,
    required this.actions,
    this.amountLabel,
    this.orderReference,
    this.showProgressBar = false,
  });

  final FinancialState state;
  final String title;
  final String message;
  final List<Widget> actions;
  final String? amountLabel;
  final String? orderReference;
  final bool showProgressBar;

  @override
  State<PaymentVisual> createState() => _PaymentVisualState();
}

class _PaymentVisualState extends State<PaymentVisual>
    with TickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(vsync: this);
  late final AnimationController _loop = AnimationController(vsync: this);
  bool _reduced = false;
  bool _hapticFiredForApproval = false;

  bool get _isApproved => widget.state == FinancialState.approved;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _animate();
  }

  @override
  void didUpdateWidget(PaymentVisual old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      if (widget.state != FinancialState.approved) {
        _hapticFiredForApproval = false;
      }
      _animate();
    }
  }

  void _animate() {
    _loop.stop();
    _loop.value = 0;

    if (_isApproved && !_hapticFiredForApproval) {
      _hapticFiredForApproval = true;
      HapticFeedback.mediumImpact();
    }

    if (_reduced) {
      _entry.stop();
      _entry.value = 1;
      return;
    }

    _entry.duration = Duration(milliseconds: _isApproved ? 1250 : 520);
    _entry.forward(from: 0);
    if (widget.state == FinancialState.checking) {
      _loop.repeat(period: const Duration(milliseconds: 2200));
    }
  }

  @override
  void dispose() {
    _entry.dispose();
    _loop.dispose();
    super.dispose();
  }

  Color _accentForState(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return switch (widget.state) {
      FinancialState.approved => const Color(0xFF16A34A),
      FinancialState.checking => cs.primary,
      FinancialState.pending => const Color(0xFFD97706),
      FinancialState.unconfirmed => const Color(0xFF64748B),
      FinancialState.launchFailed => const Color(0xFFD97706),
      FinancialState.rejected => const Color(0xFFDC2626),
      FinancialState.cancelled => const Color(0xFF64748B),
      FinancialState.expired => const Color(0xFFB45309),
    };
  }

  IconData _iconForState() {
    return switch (widget.state) {
      FinancialState.approved => LucideIcons.check,
      FinancialState.checking => LucideIcons.creditCard,
      FinancialState.pending => LucideIcons.clock,
      FinancialState.unconfirmed => LucideIcons.helpCircle,
      FinancialState.launchFailed => LucideIcons.externalLink,
      FinancialState.rejected => LucideIcons.xCircle,
      FinancialState.cancelled => LucideIcons.ban,
      FinancialState.expired => LucideIcons.timerOff,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = _accentForState(context);
    final ink = _isApproved ? Colors.white : cs.onSurface;
    final subInk = _isApproved
        ? Colors.white.withValues(alpha: 0.90)
        : context.dulce.textSecondary;

    return Scaffold(
      backgroundColor: _isApproved ? const Color(0xFF15803D) : cs.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_isApproved)
            CustomPaint(
              painter: _SuccessExpansionPainter(
                progress: _entry,
                fillColor: const Color(0xFF16A34A),
                ringColor: Colors.white.withValues(alpha: 0.16),
              ),
            ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.xxl,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: AnimatedSwitcher(
                    duration: _reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    child: Column(
                      key: ValueKey(widget.state),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: _buildStatusEmblem(accent),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        AnimatedBuilder(
                          animation: _entry,
                          builder: (_, __) {
                            final titleOpacity = _isApproved
                                ? _phase(_entry.value, 0.42, 0.76)
                                : 1.0;
                            final msgOpacity = _isApproved
                                ? _phase(_entry.value, 0.56, 0.90)
                                : 1.0;
                            return Semantics(
                              liveRegion: true,
                              child: Column(
                                children: [
                                  Opacity(
                                    opacity: titleOpacity,
                                    child: Text(
                                      widget.title,
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(
                                        color: ink,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Opacity(
                                    opacity: msgOpacity,
                                    child: Text(
                                      widget.message,
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(
                                        color: subInk,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        if (widget.amountLabel != null ||
                            widget.orderReference != null) ...[
                          const SizedBox(height: AppSpacing.xl),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            decoration: BoxDecoration(
                              color: _isApproved
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : context.dulce.creamSurface,
                              borderRadius: AppRadius.borderXl,
                              border: Border.all(
                                color: _isApproved
                                    ? Colors.white.withValues(alpha: 0.28)
                                    : context.dulce.border,
                              ),
                            ),
                            child: Column(
                              children: [
                                if (widget.amountLabel != null)
                                  Text(
                                    widget.amountLabel!,
                                    textAlign: TextAlign.center,
                                    style:
                                        theme.textTheme.headlineSmall?.copyWith(
                                      color: _isApproved
                                          ? Colors.white
                                          : cs.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                if (widget.orderReference != null) ...[
                                  if (widget.amountLabel != null)
                                    const SizedBox(height: 4),
                                  Text(
                                    'Pedido ${widget.orderReference}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: subInk,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (widget.showProgressBar) ...[
                          const SizedBox(height: AppSpacing.xl),
                          ClipRRect(
                            borderRadius: AppRadius.borderPill,
                            child: LinearProgressIndicator(
                              minHeight: 5,
                              color: accent,
                              backgroundColor: accent.withValues(alpha: 0.14),
                              semanticsLabel: widget.title,
                            ),
                          ),
                        ],
                        if (widget.actions.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xxl),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < widget.actions.length; i++) ...[
                                widget.actions[i],
                                if (i < widget.actions.length - 1)
                                  const SizedBox(height: AppSpacing.sm),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusEmblem(Color accent) {
    if (_isApproved) {
      return SizedBox(
        width: 148,
        height: 148,
        child: AnimatedBuilder(
          animation: _entry,
          builder: (_, __) {
            final scale = 0.72 +
                0.28 *
                    Curves.easeOutBack.transform(
                      _phase(_entry.value, 0.14, 0.56),
                    );
            final checkProgress = _phase(_entry.value, 0.36, 0.84);
            return Transform.scale(
              scale: scale,
              child: CustomPaint(
                painter: _ApprovedCheckPainter(
                  checkProgress: checkProgress,
                  ringProgress: _phase(_entry.value, 0.10, 0.90),
                ),
              ),
            );
          },
        ),
      );
    }

    if (widget.state == FinancialState.checking) {
      return SizedBox(
        width: 148,
        height: 148,
        child: AnimatedBuilder(
          animation: _loop,
          builder: (_, __) => CustomPaint(
            painter: _ConcentricPulsePainter(
              progress: _reduced ? 0.35 : _loop.value,
              color: accent,
            ),
            child: Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.32),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  LucideIcons.creditCard,
                  size: 32,
                  color: accent,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.11),
        shape: BoxShape.circle,
        border: Border.all(
          color: accent.withValues(alpha: 0.28),
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        _iconForState(),
        size: 40,
        color: accent,
      ),
    );
  }
}

double _phase(double value, double start, double end) => Curves.easeInOut
    .transform(((value - start) / (end - start)).clamp(0.0, 1.0));

class _SuccessExpansionPainter extends CustomPainter {
  _SuccessExpansionPainter({
    required this.progress,
    required this.fillColor,
    required this.ringColor,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color fillColor;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.36);
    final maxRadius =
        Offset(size.width, size.height).distance;
    final expand = _phase(progress.value, 0.0, 0.55);
    canvas.drawCircle(
      center,
      maxRadius * expand,
      Paint()..color = fillColor,
    );
    final ringPhase = _phase(progress.value, 0.18, 0.92);
    for (final factor in [0.18, 0.28, 0.40]) {
      canvas.drawCircle(
        center,
        size.width * factor * (0.7 + 0.3 * ringPhase),
        Paint()
          ..color = ringColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_SuccessExpansionPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor || oldDelegate.ringColor != ringColor;
}

class _ApprovedCheckPainter extends CustomPainter {
  const _ApprovedCheckPainter({
    required this.checkProgress,
    required this.ringProgress,
  });

  final double checkProgress;
  final double ringProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width * 0.34;

    // Anillos concéntricos suaves
    for (var i = 1; i <= 2; i++) {
      final r = baseRadius + i * 16.0 * ringProgress;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = Colors.white.withValues(alpha: (0.28 / i) * ringProgress)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Círculo central blanco traslúcido con borde nítido
    canvas.drawCircle(
      center,
      baseRadius,
      Paint()..color = Colors.white.withValues(alpha: 0.20),
    );
    canvas.drawCircle(
      center,
      baseRadius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );

    // Check blanco dibujado progresivamente
    if (checkProgress <= 0) return;
    final p1 = Offset(size.width * 0.34, size.height * 0.52);
    final p2 = Offset(size.width * 0.46, size.height * 0.63);
    final p3 = Offset(size.width * 0.68, size.height * 0.39);

    final path = Path()..moveTo(p1.dx, p1.dy);
    if (checkProgress <= 0.45) {
      final t = checkProgress / 0.45;
      path.lineTo(
        p1.dx + (p2.dx - p1.dx) * t,
        p1.dy + (p2.dy - p1.dy) * t,
      );
    } else {
      final t = (checkProgress - 0.45) / 0.55;
      path.lineTo(p2.dx, p2.dy);
      path.lineTo(
        p2.dx + (p3.dx - p2.dx) * t,
        p2.dy + (p3.dy - p2.dy) * t,
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ApprovedCheckPainter oldDelegate) =>
      oldDelegate.checkProgress != checkProgress ||
      oldDelegate.ringProgress != ringProgress;
}

class _ConcentricPulsePainter extends CustomPainter {
  const _ConcentricPulsePainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final minR = size.width * 0.26;
    final maxR = size.width * 0.49;

    for (var i = 0; i < 3; i++) {
      final p = (progress + i / 3) % 1.0;
      final radius = minR + (maxR - minR) * p;
      final opacity = (1.0 - p) * 0.34;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = color.withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }
  }

  @override
  bool shouldRepaint(_ConcentricPulsePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
