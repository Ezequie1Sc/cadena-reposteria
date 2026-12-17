import 'package:flutter/material.dart';

import '../../domain/entities/saved_card.dart';
import 'animated_card_preview.dart';

/// Carrusel horizontal de tarjetas guardadas con escala suave, indicadores de
/// posición y compatibilidad con una sola tarjeta.
class SavedCardCarousel extends StatefulWidget {
  const SavedCardCarousel({
    super.key,
    required this.cards,
    this.selectedCardId,
    this.onCardSelected,
  });

  final List<SavedCard> cards;
  final String? selectedCardId;
  final ValueChanged<SavedCard>? onCardSelected;

  @override
  State<SavedCardCarousel> createState() => _SavedCardCarouselState();
}

class _SavedCardCarouselState extends State<SavedCardCarousel> {
  late PageController _controller;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = _initialIndex();
    _controller = PageController(
      initialPage: _currentIndex,
      viewportFraction: widget.cards.length > 1 ? 0.88 : 1.0,
    );
  }

  int _initialIndex() {
    if (widget.selectedCardId == null) return 0;
    final idx = widget.cards.indexWhere((c) => c.id == widget.selectedCardId);
    return idx >= 0 ? idx : 0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cards.isEmpty) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 204,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.cards.length,
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
              widget.onCardSelected?.call(widget.cards[index]);
            },
            itemBuilder: (context, index) {
              final card = widget.cards[index];
              final active = index == _currentIndex;
              final metadata = CardPreviewMetadata(
                brand: card.brand,
                filledDigits: card.brand.expectedDigits,
                lastFourVisible: card.lastFour,
                cardholderName: card.cardholderName.isEmpty
                    ? card.brand.label
                    : card.cardholderName,
                expiryDisplay: card.formattedExpiry,
              );

              return AnimatedScale(
                scale: active ? 1.0 : 0.94,
                duration: const Duration(milliseconds: 220),
                child: AnimatedOpacity(
                  opacity: active ? 1.0 : 0.78,
                  duration: const Duration(milliseconds: 220),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: AnimatedCardPreview(metadata: metadata),
                  ),
                ),
              );
            },
          ),
        ),
        if (widget.cards.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.cards.length, (i) {
              final active = i == _currentIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: active ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFF6D0D1A)
                      : const Color(0xFF6D0D1A).withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(99),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}
