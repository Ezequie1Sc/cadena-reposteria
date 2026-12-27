import 'package:flutter/material.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/constants/app_assets.dart';

/// Categoría fotográfica: imagen con fondo transparente sobre un círculo
/// suave y el nombre debajo. La selección se indica con un anillo borgoña y
/// una leve escala animada.
class HomeCategoryItem extends StatelessWidget {
  const HomeCategoryItem({
    super.key,
    required this.label,
    required this.imageAsset,
    required this.selected,
    required this.onTap,
  });

  static const double size = 68;

  final String label;
  final String imageAsset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFE5A3AE) : V5Colors.burgundy;
    final disc = isDark ? const Color(0xFF221C1E) : V5Colors.white;
    final duration =
        V5Motion.resolve(context, const Duration(milliseconds: 220));
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: size + 8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: selected ? 1.0 : 0.94,
                duration: duration,
                curve: V5Motion.standard,
                child: AnimatedContainer(
                  duration: duration,
                  curve: V5Motion.standard,
                  width: size,
                  height: size,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: disc,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? accent : Colors.transparent,
                      width: 1.6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: V5Colors.black.withValues(
                          alpha: isDark ? 0.0 : 0.05,
                        ),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    imageAsset,
                    fit: BoxFit.contain,
                    cacheWidth: (size * dpr).round(),
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, __, ___) => Image.asset(
                      AppAssets.categoryPhotoDefault,
                      fit: BoxFit.contain,
                      cacheWidth: (size * dpr).round(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              AnimatedDefaultTextStyle(
                duration: duration,
                style: V5Typography.caption.copyWith(
                  color: selected ? accent : V5Colors.textSecondary(context),
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
