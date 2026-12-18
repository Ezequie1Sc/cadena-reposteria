import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_durations.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_shadows.dart';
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: AppRadius.borderDock,
              border: Border.all(color: context.dulce.border),
              boxShadow: isDark
                  ? AppShadows.floatingNavDark
                  : AppShadows.floatingNavLight,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: AppRadius.borderDock,
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    for (int i = 0; i < _commerceDestinations.length; i++)
                      Expanded(
                        child: _CommerceTab(
                          i,
                          currentIndex == i,
                          cartCount,
                          () => onTap(i),
                        ),
                      ),
                  ],
                ),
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
