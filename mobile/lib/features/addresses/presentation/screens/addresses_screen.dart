import 'package:dulcegestion_mobile/shared/widgets/loading/app_skeletons.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../orders/presentation/widgets/orders_ui.dart';
import '../../domain/entities/customer_address.dart';
import '../providers/addresses_provider.dart';
import 'address_form_screen.dart';

/// Mis direcciones: domicilios persistentes de la cuenta (GET /mis-domicilios).
///
/// En modo selección (checkout) tocar una tarjeta la devuelve; fuera de él,
/// el indicador de la tarjeta la establece como dirección principal.
class AddressesScreen extends ConsumerStatefulWidget {
  const AddressesScreen({
    super.key,
    this.selectionMode = false,
    this.selectedId,
  });
  final bool selectionMode;
  final int? selectedId;

  @override
  ConsumerState<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends ConsumerState<AddressesScreen> {
  int? _updating;

  Future<void> _add() async {
    final id = await context.push<int>(AppRoutes.addressForm);
    if (widget.selectionMode && id != null && mounted) {
      Navigator.of(context).pop(id);
    }
  }

  Future<void> _makeDefault(CustomerAddress address) async {
    if (address.isDefault || _updating != null) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _updating = address.id);
    try {
      await ref.read(addressesProvider.notifier).makeDefault(address);
      if (mounted) {
        AppToast.success(context, 'Dirección principal actualizada');
      }
    } on AppException catch (e) {
      if (mounted) AppToast.error(context, 'No se pudo actualizar', e.message);
    } on StaleAddressSession {
      return;
    } finally {
      if (mounted) setState(() => _updating = null);
    }
  }

  Future<void> _delete(CustomerAddress address) async {
    final ok = await AppConfirmationDialog.show(
      context: context,
      title: 'Eliminar dirección',
      message:
          '¿Deseas eliminar "${address.alias}" de tus domicilios guardados?',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(addressesProvider.notifier).remove(address.id);
      if (mounted) {
        AppToast.show(
          context,
          type: AppToastType.removal,
          title: 'Dirección eliminada',
        );
      }
    } on AppException catch (e) {
      if (mounted) AppToast.error(context, 'No se pudo eliminar', e.message);
    } on StaleAddressSession {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(addressesProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: OrdersTopBar(
        title: widget.selectionMode ? '¿Dónde entregamos?' : 'Mis direcciones',
      ),
      body: RefreshIndicator(
        color: V5Colors.burgundy,
        onRefresh: () => ref.read(addressesProvider.notifier).refresh(),
        child: async.when(
          skipLoadingOnRefresh: true,
          loading: () => const AddressListSkeleton(),
          error: (err, _) => AppErrorView(
            message: AppErrorView.describe(err),
            onRetry: () => ref.read(addressesProvider.notifier).refresh(),
          ),
          data: (items) {
            if (items.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 80),
                  _EmptyAddresses(),
                ],
              );
            }
            final selected = widget.selectionMode
                ? (widget.selectedId ??
                    items.where((a) => a.isDefault).firstOrNull?.id)
                : items.where((a) => a.isDefault).firstOrNull?.id;
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                V5Spacing.lg,
                V5Spacing.sm,
                V5Spacing.lg,
                V5Spacing.xxl,
              ),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: V5Spacing.md),
              itemBuilder: (_, index) {
                final address = items[index];
                return _EntryMotion(
                  key: ValueKey(address.id),
                  index: index,
                  child: AddressTile(
                    address: address,
                    selected: address.id == selected,
                    busy: _updating == address.id,
                    onTap: widget.selectionMode
                        ? () => Navigator.of(context).pop(address.id)
                        : () => _makeDefault(address),
                    onEdit: () =>
                        context.push(AppRoutes.addressForm, extra: address),
                    onDelete: () => _delete(address),
                  ),
                );
              },
            );
          },
        ),
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(
          V5Spacing.lg,
          V5Spacing.sm,
          V5Spacing.lg,
          V5Spacing.md + bottom,
        ),
        child: _AddButton(onPressed: _add),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => V5Pressable(
        child: SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: V5Colors.burgundy,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text(
              'Agregar dirección',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
}

/// Tarjeta compacta de un domicilio guardado.
class AddressTile extends StatelessWidget {
  const AddressTile({
    super.key,
    required this.address,
    required this.selected,
    required this.onTap,
    this.onEdit,
    this.onDelete,
    this.busy = false,
  });

  final CustomerAddress address;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    final duration = V5Motion.resolve(context, V5Motion.fast);
    final secondary = V5Colors.textSecondary(context);
    return Semantics(
      selected: selected,
      button: true,
      label: '${address.alias}. ${address.streetLine}',
      child: AnimatedContainer(
        duration: duration,
        curve: V5Motion.standard,
        decoration: BoxDecoration(
          color: OrderColors.surface(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? accent : Colors.transparent,
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: selected ? 0.06 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        addressKindIcon(address.kind),
                        size: 18,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          address.alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: V5Typography.body.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: V5Colors.textPrimary(context),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: busy
                            ? SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: accent,
                                ),
                              )
                            : SelectionDot(selected: selected),
                      ),
                    ],
                  ),
                  if (address.isDefault) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Dirección principal',
                      style: V5Typography.caption.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    address.streetLine,
                    style: V5Typography.body.copyWith(
                      color: V5Colors.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address.areaLine,
                    style: V5Typography.caption.copyWith(color: secondary),
                  ),
                  if (onEdit != null || onDelete != null) ...[
                    const SizedBox(height: 8),
                    Divider(height: 1, color: V5Colors.divider(context)),
                    Row(
                      children: [
                        if (onEdit != null)
                          TextButton(
                            onPressed: onEdit,
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(48, 44),
                            ),
                            child: const Text('Editar'),
                          ),
                        const Spacer(),
                        if (onDelete != null)
                          IconButton(
                            tooltip: 'Eliminar dirección',
                            onPressed: onDelete,
                            icon: Icon(
                              LucideIcons.trash2,
                              size: 17,
                              color: secondary,
                            ),
                          ),
                      ],
                    ),
                  ] else
                    const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indicador circular de selección (radio) con transición suave.
class SelectionDot extends StatelessWidget {
  const SelectionDot({super.key, required this.selected, this.size = 20});
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return AnimatedContainer(
      duration: V5Motion.resolve(context, V5Motion.fast),
      curve: V5Motion.standard,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? Colors.transparent : const Color(0xFFBDB5B5),
        border: selected ? Border.all(color: accent, width: 1.6) : null,
      ),
      child: AnimatedSwitcher(
        duration: V5Motion.resolve(context, V5Motion.fast),
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: selected
            ? Icon(
                LucideIcons.check,
                key: const ValueKey('on'),
                size: size * 0.6,
                color: accent,
              )
            : const SizedBox.shrink(key: ValueKey('off')),
      ),
    );
  }
}

class _EmptyAddresses extends StatelessWidget {
  const _EmptyAddresses();

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    return Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: 0.08),
          ),
          child: Icon(LucideIcons.mapPin, size: 32, color: accent),
        ),
        const SizedBox(height: V5Spacing.lg),
        Text(
          'Sin direcciones guardadas',
          style: V5Typography.body.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: V5Colors.textPrimary(context),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Agrega un domicilio para recibir tus pedidos.',
          style: V5Typography.caption.copyWith(
            color: V5Colors.textSecondary(context),
          ),
        ),
      ],
    );
  }
}

/// Entrada escalonada breve de las tarjetas de la lista.
class _EntryMotion extends StatelessWidget {
  const _EntryMotion({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (V5Motion.reduceMotion(context)) return child;
    final delay = (index.clamp(0, 5)) * 40;
    final total = 260 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: V5Motion.decelerate),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
