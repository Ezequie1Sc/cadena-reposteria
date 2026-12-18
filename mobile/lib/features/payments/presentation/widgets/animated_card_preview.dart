import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/entities/saved_card.dart';

/// Insignia visual limpia y consistente para las marcas soportadas por
/// Mercado Pago México (Visa, Mastercard, American Express).
class CardBrandBadge extends StatelessWidget {
  const CardBrandBadge({
    super.key,
    required this.brand,
    this.compact = false,
  });

  final CardBrand brand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final width = compact ? 42.0 : 52.0;
    final height = compact ? 28.0 : 34.0;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: switch (brand) {
          CardBrand.visa => const Color(0xFF1434CB),
          CardBrand.mastercard => const Color(0xFF1F1F1F),
          CardBrand.amex => const Color(0xFF006FCF),
          CardBrand.unknown => const Color(0xFF6D0D1A).withValues(alpha: 0.12),
        },
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: switch (brand) {
        CardBrand.visa => Text(
            'VISA',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontStyle: FontStyle.italic,
              fontSize: compact ? 11 : 13,
              letterSpacing: 0.8,
            ),
          ),
        CardBrand.mastercard => SizedBox(
            width: compact ? 24 : 28,
            height: compact ? 16 : 18,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 0,
                  child: Container(
                    width: compact ? 14 : 16,
                    height: compact ? 14 : 16,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEB001B),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  child: Container(
                    width: compact ? 14 : 16,
                    height: compact ? 14 : 16,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF79E1B).withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        CardBrand.amex => Text(
            'AMEX',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: compact ? 9.5 : 11,
              letterSpacing: 0.6,
            ),
          ),
        CardBrand.unknown => Icon(
            LucideIcons.creditCard,
            size: compact ? 16 : 18,
            color: const Color(0xFF6D0D1A),
          ),
      },
    );
  }
}

/// Tarjeta bancaria interactiva en tiempo real con giro 3D sobre el eje Y.
/// Consume exclusivamente `CardPreviewMetadata` enmascarado (nunca PAN ni CVV real).
class AnimatedCardPreview extends StatefulWidget {
  const AnimatedCardPreview({
    super.key,
    required this.metadata,
  });

  final CardPreviewMetadata metadata;

  @override
  State<AnimatedCardPreview> createState() => _AnimatedCardPreviewState();
}

class _AnimatedCardPreviewState extends State<AnimatedCardPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  late final Animation<double> _flipAnimation = CurvedAnimation(
    parent: _flipController,
    curve: Curves.easeInOutCubic,
  );

  bool get _shouldShowBack =>
      widget.metadata.isCvvFocused && !widget.metadata.brand.cvvOnFront;

  @override
  void initState() {
    super.initState();
    if (_shouldShowBack) {
      _flipController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedCardPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (_shouldShowBack) {
      if (reduced) {
        _flipController.value = 1.0;
      } else {
        _flipController.forward();
      }
    } else {
      if (reduced) {
        _flipController.value = 0.0;
      } else {
        _flipController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _flipAnimation,
        builder: (context, _) {
          final angle = _flipAnimation.value * math.pi;
          final isBack = angle > (math.pi / 2);
          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle);

          return Transform(
            alignment: Alignment.center,
            transform: matrix,
            child: isBack
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: _CardSurface(
                      child: _BackFace(metadata: widget.metadata),
                    ),
                  )
                : _CardSurface(
                    child: _FrontFace(metadata: widget.metadata),
                  ),
          );
        },
      ),
    );
  }
}

class _CardSurface extends StatelessWidget {
  const _CardSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 186),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF6D0D1A),
            Color(0xFF8B1E2D),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6D0D1A).withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned(
              right: -36,
              top: -36,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFF8C79A).withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              left: -24,
              bottom: -48,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _FrontFace extends StatelessWidget {
  const _FrontFace({required this.metadata});

  final CardPreviewMetadata metadata;

  @override
  Widget build(BuildContext context) {
    final holder = metadata.cardholderName.trim().isEmpty
        ? 'NOMBRE COMPLETO'
        : metadata.cardholderName.trim().toUpperCase();
    final expiry = metadata.expiryDisplay.trim().isEmpty
        ? 'MM/AA'
        : metadata.expiryDisplay.trim();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'DulceGestión',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Baloo 2',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: metadata.brand == CardBrand.unknown
                    ? const Icon(
                        LucideIcons.creditCard,
                        key: ValueKey('unknown'),
                        color: Colors.white70,
                        size: 22,
                      )
                    : CardBrandBadge(
                        key: ValueKey(metadata.brand),
                        brand: metadata.brand,
                        compact: true,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 34,
                height: 24,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8C79A).withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
              ),
              if (metadata.brand.cvvOnFront && metadata.isCvvFocused) ...[
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFF8C79A)),
                  ),
                  child: Text(
                    'CID ${metadata.maskedCvvDisplay}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            child: Align(
              key: ValueKey(metadata.maskedNumberDisplay),
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  metadata.maskedNumberDisplay,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    letterSpacing: 2.0,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TITULAR',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.72),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      holder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'VENCIMIENTO',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.72),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: Text(
                        expiry,
                        key: ValueKey(expiry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BackFace extends StatelessWidget {
  const _BackFace({required this.metadata});

  final CardPreviewMetadata metadata;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 38,
            color: const Color(0xFF1F1215),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4E6D8).withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'CÓDIGO DE SEGURIDAD',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF6D0D1A).withValues(alpha: 0.7),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 68,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: const Color(0xFFF8C79A),
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    metadata.maskedCvvDisplay,
                    style: const TextStyle(
                      color: Color(0xFF6D0D1A),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Icon(
                  LucideIcons.shieldCheck,
                  size: 16,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Protegido mediante tokenización segura',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
