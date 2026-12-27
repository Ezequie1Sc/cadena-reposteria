import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/images/app_images.dart';

/// Tarjeta de producto del Home: fotografía protagonista, favorito discreto,
/// nombre, precio en borgoña y botón compacto para agregar al carrito.
class HomeProductCard extends StatelessWidget {
  const HomeProductCard({
    super.key,
    required this.name,
    required this.price,
    required this.imageUrl,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    this.onAddToCart,
    this.heroTag,
    this.soldOut = false,
  });

  final String name;
  final Money price;
  final String? imageUrl;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  /// `null` cuando no hay existencias.
  final VoidCallback? onAddToCart;
  final String? heroTag;
  final bool soldOut;

  static const double _radius = 18;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1C1719) : V5Colors.white;
    final accent = isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy;
    final textPrimary = V5Colors.textPrimary(context);

    Widget image = AppNetworkImage(
      imageUrl: imageUrl,
      borderRadius: BorderRadius.circular(_radius - 6),
    );
    if (heroTag != null) image = Hero(tag: heroTag!, child: image);

    return Semantics(
      container: true,
      child: DecoratedBox(
        // La sombra va fuera del recorte para no oscurecer la tarjeta.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: V5Colors.black.withValues(alpha: 0.06),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
            side: isDark
                ? BorderSide(color: V5Colors.border(context))
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        image,
                        if (soldOut)
                          const Positioned(
                            left: 8,
                            top: 8,
                            child: _Chip(label: 'Agotado'),
                          ),
                        Positioned(
                          right: 6,
                          top: 6,
                          child: _FavoriteButton(
                            isFavorite: isFavorite,
                            onPressed: onToggleFavorite,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V5Typography.body.copyWith(
                        color: textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              price.format(),
                              style: V5Typography.body.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                        _AddButton(onPressed: onAddToCart, name: name),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.isFavorite, required this.onPressed});

  final bool isFavorite;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: V5Colors.white.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: isFavorite ? 'Quitar de favoritos' : 'Agregar a favoritos',
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        padding: EdgeInsets.zero,
        icon: AnimatedSwitcher(
          duration: V5Motion.resolve(context, V5Motion.fast),
          transitionBuilder: (child, anim) =>
              ScaleTransition(scale: anim, child: child),
          child: Icon(
            isFavorite ? Icons.favorite_rounded : LucideIcons.heart,
            key: ValueKey(isFavorite),
            size: 17,
            color: V5Colors.burgundy,
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onPressed, required this.name});

  final VoidCallback? onPressed;
  final String name;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: enabled ? 'Agregar al carrito' : 'Sin existencias',
      child: Semantics(
        button: true,
        enabled: enabled,
        label: enabled ? 'Agregar $name al carrito' : '$name sin existencias',
        excludeSemantics: true,
        child: Material(
          color: enabled
              ? V5Colors.burgundy
              : V5Colors.burgundy.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(10),
            child: const SizedBox(
              width: 32,
              height: 32,
              child: Icon(LucideIcons.plus, size: 18, color: V5Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: V5Colors.white.withValues(alpha: 0.92),
        borderRadius: V5Radius.borderPill,
      ),
      child: Text(
        label,
        style: V5Typography.caption.copyWith(
          color: V5Colors.burgundy,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
