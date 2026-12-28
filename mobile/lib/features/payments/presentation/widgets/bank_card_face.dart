import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../domain/entities/saved_card.dart';

/// Representación premium de una tarjeta guardada.
///
/// Solo muestra lo que devuelve la cartera (marca, últimos cuatro y
/// vencimiento). Sin datos, muestra marcadores neutros: nunca inventa
/// marcas, números, titulares ni fechas.
class BankCardFace extends StatelessWidget {
  const BankCardFace({
    super.key,
    this.card,
    this.primary = true,
    this.selected = false,
    this.holderLabel,
  });

  final SavedCard? card;

  /// Borgoña para la tarjeta principal; ciruela oscuro para las demás.
  final bool primary;
  final bool selected;

  /// Texto de titular para la vista previa de alta (p. ej. «TITULAR»).
  final String? holderLabel;

  static const _burgundy = Color(0xFF6D0D1A);
  static const _plum = Color(0xFF2E2427);

  @override
  Widget build(BuildContext context) {
    final c = card;
    final base = primary ? _burgundy : _plum;
    final muted = Colors.white.withValues(alpha: 0.72);
    final number =
        c == null ? '•••• •••• •••• ••••' : '•••• •••• •••• ${c.lastFour}';
    final caption = c == null
        ? null
        : c.isExpired
            ? 'VENCIDA ${c.formattedExpiry}'
            : 'VENCE ${c.formattedExpiry}';

    return AspectRatio(
      aspectRatio: 1.75,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(base, Colors.white, 0.06)!,
              base,
              Color.lerp(base, Colors.black, 0.18)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: base.withValues(alpha: selected ? 0.38 : 0.22),
              blurRadius: selected ? 22 : 14,
              offset: Offset(0, selected ? 10 : 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.creditCard, size: 20, color: muted),
                  const Spacer(),
                  if (c != null)
                    _BrandMark(brand: c.brand)
                  else
                    Icon(LucideIcons.nfc, size: 20, color: muted),
                ],
              ),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  number,
                  semanticsLabel: c == null
                      ? 'Número de tarjeta'
                      : 'Terminación ${c.lastFour}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.6,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      caption ?? (holderLabel ?? ''),
                      style: V5Typography.caption.copyWith(
                        color: muted,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  if (c == null)
                    Text(
                      'MM/AA',
                      style: V5Typography.caption.copyWith(
                        color: muted,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else if (c.isDefault)
                    Icon(
                      LucideIcons.circleCheck,
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.brand});
  final CardBrand brand;

  @override
  Widget build(BuildContext context) => switch (brand) {
        CardBrand.visa => const Text(
            'VISA',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: 1,
            ),
          ),
        CardBrand.mastercard => SizedBox(
            width: 38,
            height: 24,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEB001B),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF79E1B).withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        CardBrand.amex => const Text(
            'AMEX',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        // Marca no reportada: no se presenta ninguna.
        CardBrand.unknown => const SizedBox.shrink(),
      };
}
