import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/utils/money.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/commerce/sold_out_overlay.dart';
import '../../../../shared/widgets/images/app_images.dart';

/// Tarjeta editorial de producto (Home, catálogo y favoritos): fotografía 4:5
/// redondeada sin contenedor, favorito blanco arriba a la derecha, agregar
/// borgoña abajo a la derecha y, debajo, nombre, categoría y precio.
class HomeProductCard extends StatelessWidget {
  const HomeProductCard({
    super.key,
    required this.name,
    required this.price,
    required this.imageUrl,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    this.category,
    this.onAddToCart,
    this.heroTag,
    this.soldOut = false,
  });

  /// Relación de aspecto de la fotografía (ancho / alto).
  static const double imageAspect = 4 / 5;

  /// Alto del bloque de texto a escala 1.0 (nombre en dos líneas, categoría
  /// y precio).
  static const double textBlockHeight = 92;

  /// Alto total recomendado para la celda de la rejilla.
  static double extentFor(double width, double textScale) =>
      width / imageAspect + textBlockHeight * textScale.clamp(1.0, 2.0);

  static const double _radius = 18;

  final String name;
  final Money price;
  final String? imageUrl;
  final String? category;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  /// `null` cuando no se puede agregar (p. ej., sin existencias).
  final VoidCallback? onAddToCart;
  final String? heroTag;
  final bool soldOut;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy;
    final radius = BorderRadius.circular(_radius);

    Widget image = ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppNetworkImage(imageUrl: imageUrl, memCacheWidth: 600),
          SoldOutOverlay(visible: soldOut),
        ],
      ),
    );
    if (heroTag != null) image = Hero(tag: heroTag!, child: image);

    return Semantics(
      container: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: imageAspect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  Positioned(
                    right: 8,
                    top: 8,
                    child: ProductFavoriteButton(
                      isFavorite: isFavorite,
                      onPressed: onToggleFavorite,
                    ),
                  ),
                  if (!soldOut)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: ProductAddButton(
                        onPressed: onAddToCart,
                        name: name,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: V5Typography.body.copyWith(
                      color: V5Colors.textPrimary(context),
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      height: 1.25,
                    ),
                  ),
                  if (category != null && category!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      category!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V5Typography.caption.copyWith(
                        color: V5Colors.textSecondary(context),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  PriceText(
                    money: price,
                    maxLines: 1,
                    style: V5Typography.body.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Favorito circular blanco sobre fotografía.
class ProductFavoriteButton extends StatelessWidget {
  const ProductFavoriteButton({
    super.key,
    required this.isFavorite,
    required this.onPressed,
    this.size = 34,
  });

  final bool isFavorite;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: V5Colors.white,
      shape: const CircleBorder(),
      elevation: 1.5,
      shadowColor: Colors.black26,
      child: IconButton(
        tooltip: isFavorite ? 'Quitar de favoritos' : 'Agregar a favoritos',
        onPressed: onPressed,
        constraints: BoxConstraints.tightFor(width: size, height: size),
        padding: EdgeInsets.zero,
        icon: AnimatedSwitcher(
          duration: V5Motion.resolve(context, V5Motion.fast),
          transitionBuilder: (child, anim) =>
              ScaleTransition(scale: anim, child: child),
          child: Icon(
            isFavorite ? Icons.favorite_rounded : LucideIcons.heart,
            key: ValueKey(isFavorite),
            size: size * 0.5,
            color: V5Colors.burgundy,
          ),
        ),
      ),
    );
  }
}

/// Botón circular borgoña para agregar al carrito.
class ProductAddButton extends StatelessWidget {
  const ProductAddButton({
    super.key,
    required this.onPressed,
    required this.name,
    this.size = 34,
  });

  final VoidCallback? onPressed;
  final String name;
  final double size;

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
              : V5Colors.burgundy.withValues(alpha: 0.35),
          shape: const CircleBorder(),
          elevation: enabled ? 2 : 0,
          shadowColor: V5Colors.burgundy.withValues(alpha: 0.4),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                LucideIcons.plus,
                size: size * 0.53,
                color: V5Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
