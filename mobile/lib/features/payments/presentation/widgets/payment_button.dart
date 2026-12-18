import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum PaymentButtonState {
  idle,
  validating,
  processing,
  disabled,
}

/// Botón principal de pago reutilizable con protección contra pulsaciones
/// múltiples, respuesta háptica ligera y transición suave de estado.
class PaymentButton extends StatefulWidget {
  const PaymentButton({
    super.key,
    required this.label,
    this.onPressed,
    this.state = PaymentButtonState.idle,
  });

  final String label;
  final VoidCallback? onPressed;
  final PaymentButtonState state;

  @override
  State<PaymentButton> createState() => _PaymentButtonState();
}

class _PaymentButtonState extends State<PaymentButton> {
  bool _pressed = false;
  DateTime? _lastTap;

  bool get _isBusy =>
      widget.state == PaymentButtonState.validating ||
      widget.state == PaymentButtonState.processing;

  bool get _isEnabled =>
      widget.onPressed != null &&
      widget.state == PaymentButtonState.idle &&
      !_isBusy;

  void _handleTap() {
    if (!_isEnabled) return;
    final now = DateTime.now();
    if (_lastTap != null &&
        now.difference(_lastTap!) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastTap = now;
    HapticFeedback.lightImpact();
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final displayText = switch (widget.state) {
      PaymentButtonState.validating => 'Validando datos…',
      PaymentButtonState.processing => 'Procesando pago…',
      PaymentButtonState.idle || PaymentButtonState.disabled => widget.label,
    };

    return Semantics(
      button: true,
      enabled: _isEnabled,
      label: displayText,
      child: GestureDetector(
        onTapDown: _isEnabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: _isEnabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: _isEnabled ? () => setState(() => _pressed = false) : null,
        child: AnimatedScale(
          scale: (!reduced && _pressed) ? 0.985 : 1.0,
          duration: const Duration(milliseconds: 140),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: _isEnabled ? _handleTap : null,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF6D0D1A),
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    const Color(0xFF6D0D1A).withValues(alpha: 0.42),
                disabledForegroundColor: Colors.white.withValues(alpha: 0.85),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _isBusy
                    ? Row(
                        key: ValueKey(widget.state),
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              displayText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        displayText,
                        key: ValueKey(displayText),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
