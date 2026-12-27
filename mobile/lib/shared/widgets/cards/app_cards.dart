import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/app_durations.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_shadows.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme_extensions.dart';
import '../../../core/utils/money.dart';
import '../commerce/app_commerce_widgets.dart';
import '../feedback/app_toast.dart';
import '../images/app_images.dart';
import '../inputs/app_inputs.dart';

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.name,
    required this.price,
    required this.imageUrl,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onAddToCart,
    this.stockBadge,
    this.heroTag,
  });

  final String name;
  final Money price;
  final String? imageUrl;
  final bool isFavorite;
  final VoidCallback onTap;
  final Future<void> Function() onToggleFavorite;
  final Future<bool> Function()? onAddToCart;
  final String? stockBadge;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final img = AppNetworkImage(
      imageUrl: imageUrl,
      width: double.infinity,
      height: double.infinity,
      borderRadius: AppRadius.borderLg,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: AppRadius.borderXl,
        border: Border.all(color: context.dulce.border),
        boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.borderXl,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(7, 7, 7, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      heroTag != null ? Hero(tag: heroTag!, child: img) : img,
                      if (stockBadge != null)
                        Positioned(
                          left: 8,
                          top: 8,
                          right: 46,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surface.withValues(alpha: 0.94),
                                borderRadius: AppRadius.borderPill,
                                border: Border.all(color: context.dulce.border),
                              ),
                              child: Text(
                                stockBadge!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      fontSize: 10,
                                      letterSpacing: 0.2,
                                      color: stockBadge == 'Agotado'
                                          ? cs.error
                                          : context.dulce.success,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Material(
                          color: cs.surface.withValues(alpha: 0.92),
                          elevation: 1,
                          shadowColor: const Color(0x266D0D1A),
                          shape: const CircleBorder(),
                          child: SizedBox(
                            width: 34,
                            height: 34,
                            child: FavoriteButton(
                              isFavorite: isFavorite,
                              onToggle: onToggleFavorite,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 2, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: PriceText(
                          money: price,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _AddProductButton(onAdd: onAddToCart),
                    ],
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

class _AddProductButton extends StatefulWidget {
  const _AddProductButton({required this.onAdd});

  final Future<bool> Function()? onAdd;

  @override
  State<_AddProductButton> createState() => _AddProductButtonState();
}

class _AddProductButtonState extends State<_AddProductButton> {
  Timer? _reset;
  bool _adding = false;
  bool _added = false;

  Future<void> _add() async {
    setState(() => _adding = true);
    final added = await widget.onAdd!();
    if (!mounted) return;
    setState(() {
      _adding = false;
      _added = added;
    });
    _reset?.cancel();
    if (added) {
      _reset = Timer(const Duration(milliseconds: 850), () {
        if (mounted) setState(() => _added = false);
      });
    }
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: 'Agregar al carrito',
      onPressed: widget.onAdd == null || _adding ? null : _add,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: _added ? context.dulce.success : colors.primary,
        foregroundColor: colors.onPrimary,
        disabledBackgroundColor: colors.surfaceContainerHighest,
        disabledForegroundColor: colors.onSurfaceVariant,
        shape: const CircleBorder(),
      ),
      icon: AnimatedSwitcher(
        duration: AppDurations.resolve(context, AppDurations.micro),
        transitionBuilder: (child, anim) =>
            ScaleTransition(scale: anim, child: child),
        child: Icon(
          _added ? LucideIcons.check : LucideIcons.plus,
          key: ValueKey(_added),
          size: 18,
        ),
      ),
    );
  }
}

class FeaturedProductCard extends ProductCard {
  const FeaturedProductCard({
    super.key,
    required super.name,
    required super.price,
    required super.imageUrl,
    required super.isFavorite,
    required super.onTap,
    required super.onToggleFavorite,
    required super.onAddToCart,
    super.stockBadge,
    super.heroTag,
  });
}

/// Medallón circular editorial para el carrusel horizontal de categorías en Inicio.
class CategoryCircleItem extends StatelessWidget {
  const CategoryCircleItem({
    super.key,
    required this.label,
    required this.iconAsset,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String iconAsset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: AppRadius.borderLg,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 74,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: AppDurations.resolve(context, AppDurations.micro),
                curve: Curves.easeOutCubic,
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: selected ? cs.primary : context.dulce.searchFill,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? cs.primary : context.dulce.border,
                    width: selected ? 1.5 : 1,
                  ),
                  boxShadow:
                      selected && !isDark ? AppShadows.primaryButton : const [],
                ),
                alignment: Alignment.center,
                child: AppSvgAsset(
                  iconAsset,
                  width: 28,
                  height: 28,
                  color: selected ? cs.onPrimary : cs.primary,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.1,
                      color: selected ? cs.primary : cs.onSurface,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.iconAsset,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? iconAsset;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: AppDurations.resolve(context, AppDurations.micro),
      decoration: BoxDecoration(
        color: selected ? cs.primary : cs.surface,
        borderRadius: AppRadius.borderPill,
        border: Border.all(
          color: selected ? cs.primary : context.dulce.border,
        ),
        boxShadow: selected && !isDark ? AppShadows.primaryButton : const [],
      ),
      child: InkWell(
        borderRadius: AppRadius.borderPill,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (iconAsset != null) ...[
                AppSvgAsset(
                  iconAsset!,
                  width: 18,
                  height: 18,
                  color: selected ? cs.onPrimary : cs.primary,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: selected ? cs.onPrimary : cs.primary,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w600,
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

class CartItemCard extends StatelessWidget {
  const CartItemCard({
    super.key,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.imageUrl,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
    this.maxStock,
    this.availability,
  });

  final String name;
  final Money unitPrice;
  final int quantity;
  final String? imageUrl;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;
  final int? maxStock;
  final String? availability;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: AppRadius.borderXl,
        border: Border.all(color: context.dulce.border),
        boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppNetworkImage(
            imageUrl: imageUrl,
            width: 84,
            height: 84,
            borderRadius: AppRadius.borderLg,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 4),
                if (quantity > 1)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PriceText(
                        money: unitPrice,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        ' por unidad',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                PriceText(
                  money: unitPrice.multiply(quantity),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (availability != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      availability!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.dulce.warning,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                const SizedBox(height: 8),
                OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  overflowAlignment: OverflowBarAlignment.start,
                  children: [
                    AppQuantitySelector(
                      quantity: quantity,
                      maxQuantity: maxStock,
                      compact: true,
                      onDecrement: onDecrement,
                      onIncrement: onIncrement,
                    ),
                    Material(
                      color: cs.error.withValues(alpha: 0.08),
                      shape: const CircleBorder(),
                      child: IconButton(
                        onPressed: onRemove,
                        tooltip: 'Eliminar producto',
                        visualDensity: VisualDensity.compact,
                        color: cs.error,
                        icon: const Icon(LucideIcons.trash2, size: 17),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.folio,
    this.dateLabel,
    required this.status,
    required this.paymentStatus,
    required this.modality,
    required this.total,
    required this.itemCount,
    required this.onTap,
  });

  final String folio;
  final String? dateLabel;
  final String status;
  final String paymentStatus;
  final String modality;
  final Money total;
  final int itemCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compactFolio = folio.length > 18
        ? 'Pedido · …${folio.substring(folio.length - 10)}'
        : 'Pedido #$folio';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: AppRadius.borderXl,
        border: Border.all(color: context.dulce.border),
        boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.borderXl,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (dateLabel != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                dateLabel!,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          Text(
                            compactFolio,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            semanticsLabel: 'Pedido $folio',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copiar folio completo',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: folio));
                        AppToast.info(
                          context,
                          'Folio copiado',
                          folio,
                        );
                      },
                      icon: Icon(
                        LucideIcons.copy,
                        size: 16,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    OrderStatusBadge(status: status),
                    DeliveryStatusBadge(modality: modality),
                    PaymentStatusBadge(status: paymentStatus),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                OverflowBar(
                  overflowAlignment: OverflowBarAlignment.start,
                  spacing: 8,
                  alignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$itemCount ${itemCount == 1 ? 'producto' : 'productos'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    PriceText(
                      money: total,
                      includeCurrencyCode: true,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Consultar pedido',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Icon(
                      LucideIcons.arrowRight,
                      size: 16,
                      color: cs.primary,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BranchCard extends StatelessWidget {
  const BranchCard({
    super.key,
    required this.name,
    required this.address,
    this.phone,
    this.distanceLabel,
    this.selected = false,
    required this.onTap,
  });

  final String name;
  final String address;
  final String? phone;
  final String? distanceLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: AppDurations.resolve(context, AppDurations.micro),
      decoration: BoxDecoration(
        color: selected
            ? context.dulce.activePill.withValues(alpha: 0.5)
            : cs.surface,
        borderRadius: AppRadius.borderXl,
        border: Border.all(
          color: selected ? cs.primary : context.dulce.border,
          width: selected ? 1.5 : 1,
        ),
        boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
      ),
      child: InkWell(
        borderRadius: AppRadius.borderXl,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.1),
                  borderRadius: AppRadius.borderMd,
                ),
                child: Icon(LucideIcons.store, size: 20, color: cs.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(address, style: Theme.of(context).textTheme.bodySmall),
                    if (phone != null && phone!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Tel: $phone',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    if (distanceLabel != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        distanceLabel!,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: cs.primary,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                selected ? LucideIcons.checkCircle2 : LucideIcons.chevronRight,
                size: 18,
                color: selected ? cs.primary : context.dulce.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AddressCard extends StatelessWidget {
  const AddressCard({
    super.key,
    required this.alias,
    required this.summary,
    required this.recipient,
    this.isDefault = false,
    this.selected = false,
    this.onTap,
    this.onEdit,
    this.onDelete,
  });

  final String alias;
  final String summary;
  final String recipient;
  final bool isDefault;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: AppDurations.resolve(context, AppDurations.micro),
      decoration: BoxDecoration(
        color: selected
            ? context.dulce.activePill.withValues(alpha: 0.5)
            : cs.surface,
        borderRadius: AppRadius.borderXl,
        border: Border.all(
          color: selected ? cs.primary : context.dulce.border,
          width: selected ? 1.5 : 1,
        ),
        boxShadow: isDark ? AppShadows.cardDark : AppShadows.cardLight,
      ),
      child: InkWell(
        borderRadius: AppRadius.borderXl,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.mapPin, size: 18, color: cs.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      alias,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (isDefault)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.1),
                        borderRadius: AppRadius.borderPill,
                      ),
                      child: Text(
                        'Principal',
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: cs.primary),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(summary, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 2),
              Text(recipient, style: Theme.of(context).textTheme.bodySmall),
              if (onEdit != null || onDelete != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (onEdit != null)
                      TextButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(LucideIcons.pencil, size: 14),
                        label: const Text('Editar'),
                      ),
                    if (onDelete != null)
                      TextButton.icon(
                        onPressed: onDelete,
                        style: TextButton.styleFrom(foregroundColor: cs.error),
                        icon: const Icon(LucideIcons.trash2, size: 14),
                        label: const Text('Eliminar'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PaymentMethodCard extends StatelessWidget {
  const PaymentMethodCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AppRadioTile<bool>(
      value: true,
      groupValue: selected ? true : null,
      title: title,
      subtitle: subtitle,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 19, color: cs.primary),
      ),
      onChanged: (_) => onTap(),
    );
  }
}

class NotificationCard extends StatelessWidget {
  const NotificationCard({
    super.key,
    required this.title,
    required this.message,
    required this.timestampLabel,
    required this.icon,
    this.unread = false,
    this.onTap,
  });

  final String title;
  final String message;
  final String timestampLabel;
  final IconData icon;
  final bool unread;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color:
          unread ? context.dulce.activePill.withValues(alpha: 0.4) : cs.surface,
      child: InkWell(
        borderRadius: AppRadius.borderXl,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: cs.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(message, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Text(
                      timestampLabel,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
