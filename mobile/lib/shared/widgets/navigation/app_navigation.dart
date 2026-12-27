import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_durations.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_theme_extensions.dart';
import '../../../core/constants/app_assets.dart';
import '../images/app_images.dart';

class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Regresar',
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      icon: Icon(
        LucideIcons.chevronLeft,
        size: 22,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const AppHeader({
    super.key,
    required this.title,
    this.showBack = true,
    this.actions,
  });

  final String title;
  final bool showBack;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: showBack ? const AppBackButton() : null,
      automaticallyImplyLeading: showBack,
      title: Text(title),
      actions: actions,
    );
  }
}

class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  letterSpacing: -0.2,
                ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  actionLabel!,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(width: 4),
                Icon(
                  LucideIcons.arrowRight,
                  size: 14,
                  color: cs.primary,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class CartBadge extends StatelessWidget {
  const CartBadge({
    super.key,
    required this.count,
    required this.child,
  });

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        if (count > 0)
          Positioned(
            right: -6,
            top: -5,
            child: AnimatedSwitcher(
              duration: AppDurations.resolve(context, AppDurations.micro),
              transitionBuilder: (c, anim) =>
                  ScaleTransition(scale: anim, child: c),
              child: Container(
                key: ValueKey(count),
                padding:
                    const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: AppRadius.borderPill,
                  border: Border.all(
                    color: cs.surface,
                    width: 1.5,
                  ),
                ),
                constraints: const BoxConstraints(minWidth: 19),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: cs.onPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class NotificationBadge extends StatelessWidget {
  const NotificationBadge({
    super.key,
    required this.hasUnread,
    required this.child,
  });

  final bool hasUnread;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        if (hasUnread)
          Positioned(
            right: 1,
            top: 1,
            child: Container(
              width: 8.5,
              height: 8.5,
              decoration: BoxDecoration(
                color: AppColors.cherry,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.surface,
                  width: 1.4,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

const _commerceDestinations = [
  (AppAssets.navHome, 'Inicio'),
  (AppAssets.categoryAll, 'Productos'),
  (AppAssets.navCart, 'Carrito'),
  (AppAssets.navOrders, 'Pedidos'),
  (AppAssets.navProfile, 'Perfil'),
];

class _CommerceTab extends StatelessWidget {
  const _CommerceTab(this.index, this.selected, this.count, this.onTap);

  final int index;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (svgPath, label) = _commerceDestinations[index];
    final cart = index == 2;
    final iconColor = selected ? c.primary : c.onSurfaceVariant;

    final iconWidget = AppSvgAsset(
      svgPath,
      width: 21,
      height: 21,
      color: iconColor,
      excludeFromSemantics: true,
    );

    final pill = AnimatedContainer(
      duration: AppDurations.resolve(context, AppDurations.micro),
      curve: Curves.easeOutCubic,
      width: 50,
      height: 34,
      decoration: BoxDecoration(
        color: selected ? context.dulce.activePill : Colors.transparent,
        borderRadius: AppRadius.borderPill,
      ),
      alignment: Alignment.center,
      child: cart ? CartBadge(count: count, child: iconWidget) : iconWidget,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: cart ? 'Carrito, $count unidades' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: AppRadius.borderXl,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              pill,
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.1,
                        color: selected ? c.primary : c.onSurfaceVariant,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Navegación inferior flotante V5.0 con carrito central elevado.
///
/// Conserva el contrato de índices del `StatefulShellRoute`
/// (0 Inicio, 1 Productos, 2 Carrito, 3 Pedidos, 4 Perfil).
class AppBottomNavigation extends StatelessWidget {
  const AppBottomNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.cartCount = 0,
  });

  final int currentIndex;
  final int cartCount;
  final ValueChanged<int> onTap;

  static const double cartButtonSize = 54;

  static const _items = [
    (LucideIcons.house, 'Inicio'),
    (LucideIcons.layoutGrid, 'Productos'),
    (LucideIcons.shoppingCart, 'Carrito'),
    (LucideIcons.receiptText, 'Pedidos'),
    (LucideIcons.userRound, 'Perfil'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1C1719) : Colors.white;

    void select(int i) {
      HapticFeedback.selectionClick();
      onTap(i);
    }

    // Sin fondo propio: la barra flota sobre el contenido
    // (MainShellScreen usa Scaffold.extendBody).
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        // Margen superior para el carrito elevado.
        padding: const EdgeInsets.fromLTRB(14, 22, 14, 2),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(24),
                border: isDark ? Border.all(color: context.dulce.border) : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
                    blurRadius: 22,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      Expanded(
                        child: _FloatingTab(
                          icon: _items[i].$1,
                          label: _items[i].$2,
                          selected: currentIndex == i,
                          isCart: i == 2,
                          cartCount: cartCount,
                          onTap: () => select(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Carrito central elevado con curvatura del color del fondo.
            Positioned(
              top: -cartButtonSize / 2 + 2,
              child: _CartButton(
                count: cartCount,
                selected: currentIndex == 2,
                onTap: () => select(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingTab extends StatelessWidget {
  const _FloatingTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.isCart,
    required this.cartCount,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool isCart;
  final int cartCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final active = isDark ? const Color(0xFFE5A3AE) : AppColors.burgundy;
    final inactive = context.dulce.textSecondary;
    final color = selected ? active : inactive;
    final duration =
        AppDurations.resolve(context, const Duration(milliseconds: 240));

    return Semantics(
      button: true,
      selected: selected,
      label: isCart ? 'Carrito, $cartCount unidades' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // El carrito reserva el hueco que ocupa su botón elevado.
              SizedBox(
                height: 22,
                child: isCart
                    ? null
                    : TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: color),
                        duration: duration,
                        builder: (_, c, __) => Icon(icon, size: 21, color: c),
                      ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedDefaultTextStyle(
                  duration: duration,
                  style: (Theme.of(context).textTheme.labelSmall ??
                          const TextStyle(fontSize: 11))
                      .copyWith(
                    fontSize: 11,
                    letterSpacing: 0.1,
                    color: color,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  child: Text(label, maxLines: 1),
                ),
              ),
              const SizedBox(height: 4),
              // Indicador inferior animado de la sección activa.
              AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                width: selected ? 16 : 0,
                height: 3,
                decoration: BoxDecoration(
                  color: active,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartButton extends StatelessWidget {
  const _CartButton({
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const size = AppBottomNavigation.cartButtonSize;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final duration =
        AppDurations.resolve(context, const Duration(milliseconds: 220));
    final hasItems = count > 0;

    // Vacío: fondo neutro e icono gris (borgoña si es la sección activa).
    // Con productos: borgoña, icono blanco y contador real.
    final neutral = isDark ? const Color(0xFF2A2326) : const Color(0xFFF1ECED);
    final background = hasItems ? AppColors.burgundy : neutral;
    final activeAccent = isDark ? const Color(0xFFE5A3AE) : AppColors.burgundy;
    final iconColor = hasItems
        ? Colors.white
        : (selected ? activeAccent : context.dulce.textSecondary);
    final shadow = hasItems
        ? AppColors.burgundy.withValues(alpha: isDark ? 0.45 : 0.30)
        : Colors.black.withValues(alpha: isDark ? 0.35 : 0.10);

    return ExcludeSemantics(
      // La pestaña inferior ya expone «Carrito, N unidades».
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            border: hasItems
                ? null
                : Border.all(color: context.dulce.border, width: 1),
            boxShadow: [
              BoxShadow(
                color: shadow,
                blurRadius: hasItems ? 14 : 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: iconColor),
                    duration: duration,
                    builder: (_, c, __) =>
                        Icon(LucideIcons.shoppingCart, size: 23, color: c),
                  ),
                  Positioned(
                    right: 9,
                    top: 9,
                    child: AnimatedSwitcher(
                      duration: duration,
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(scale: a, child: c),
                      ),
                      child: hasItems
                          ? Container(
                              key: ValueKey(count),
                              constraints: const BoxConstraints(minWidth: 17),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                count > 99 ? '99+' : '$count',
                                textAlign: TextAlign.center,
                                textScaler: TextScaler.noScaling,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.burgundy,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(key: ValueKey('empty')),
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

class AppRailNavigation extends StatelessWidget {
  const AppRailNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.cartCount = 0,
  });

  static const minWidth = 840.0;
  static const minHeight = 560.0;

  final int currentIndex;
  final int cartCount;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: context.dulce.border)),
          ),
          child: SafeArea(
            right: false,
            child: SizedBox(
              width: 96,
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shrinkWrap: true,
                children: [
                  for (int i = 0; i < _commerceDestinations.length; i++)
                    _CommerceTab(
                      i,
                      currentIndex == i,
                      cartCount,
                      () => onTap(i),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}
