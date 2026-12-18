import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/entities/saved_card.dart';

/// Pantalla de procesamiento financiero con círculos concéntricos animados,
/// icono de tarjeta y etapa real (sin porcentajes inventados ni mascota).
class PaymentProcessingScreen extends StatefulWidget {
  const PaymentProcessingScreen({
    super.key,
    required this.stage,
    this.amountLabel,
  });

  final NativePaymentStage stage;
  final String? amountLabel;

  @override
  State<PaymentProcessingScreen> createState() =>
      _PaymentProcessingScreenState();
}

class _PaymentProcessingScreenState extends State<PaymentProcessingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  child: SizedBox(
                    width: 140,
                    height: 140,
                    child: AnimatedBuilder(
                      animation: _pulse,
                      builder: (_, __) {
                        final t = _pulse.value;
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 84 + (52 * t),
                              height: 84 + (52 * t),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFF6D0D1A)
                                      .withValues(alpha: (1 - t) * 0.35),
                                  width: 2,
                                ),
                              ),
                            ),
                            Container(
                              width: 76,
                              height: 76,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF6D0D1A)
                                    .withValues(alpha: 0.12),
                              ),
                              child: const Icon(
                                LucideIcons.creditCard,
                                color: Color(0xFF6D0D1A),
                                size: 34,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  widget.stage.label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontFamily: 'Baloo 2',
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (widget.amountLabel != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    widget.amountLabel!,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: const Color(0xFF6D0D1A),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
                const SizedBox(height: 16),
                const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Color(0xFF6D0D1A),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'No cierres esta pantalla. Tu operación está protegida con idempotencia y cifrado.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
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
