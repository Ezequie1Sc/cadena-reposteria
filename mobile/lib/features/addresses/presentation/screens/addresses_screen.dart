import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/buttons/app_buttons.dart';
import '../../../../shared/widgets/cards/app_cards.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../providers/addresses_provider.dart';

class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key, this.selectionMode = false});
  final bool selectionMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(addressesProvider);
    Future<void> addAddress({
      bool useLocation = false,
      bool useMap = false,
    }) async {
      final id = await context.push<int>(
        AppRoutes.addressForm,
        extra: useMap ? 'map' : useLocation,
      );
      if (selectionMode && id != null && context.mounted) {
        Navigator.of(context).pop(id);
      }
    }

    return Scaffold(
      appBar: AppHeader(
        title: selectionMode ? '¿Dónde entregamos?' : 'Mis direcciones',
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(addressesProvider.notifier).refresh(),
        child: async.when(
          loading: () => const OrderSkeleton(),
          error: (err, _) => AppErrorView(
            message: AppErrorView.describe(err),
            onRetry: () => ref.read(addressesProvider.notifier).refresh(),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const AppEmptyState(
                icon: LucideIcons.mapPin,
                title: 'Sin direcciones guardadas',
                message:
                    'Registra una dirección para cotizar entregas a domicilio.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              itemCount: items.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.md),
              itemBuilder: (_, idx) {
                final addr = items[idx];
                return AddressCard(
                  alias: addr.alias,
                  summary: addr.formattedLine,
                  recipient: '${addr.recipient} · ${addr.phone}',
                  isDefault: addr.isDefault,
                  onTap: () {
                    if (selectionMode) {
                      Navigator.of(context).pop(addr.id);
                    }
                  },
                  onEdit: () =>
                      context.push(AppRoutes.addressForm, extra: addr),
                  onDelete: () async {
                    final ok = await AppConfirmationDialog.show(
                      context: context,
                      title: 'Eliminar dirección',
                      message:
                          '¿Deseas eliminar "${addr.alias}" de tus domicilios guardados?',
                      confirmLabel: 'Eliminar',
                      destructive: true,
                    );
                    if (!ok) return;
                    try {
                      await ref
                          .read(addressesProvider.notifier)
                          .remove(addr.id);
                      if (context.mounted) {
                        AppToast.success(
                          context,
                          'Dirección eliminada',
                          addr.alias,
                        );
                      }
                    } on AppException catch (e) {
                      if (context.mounted) {
                        AppToast.error(context, 'Error', e.message);
                      }
                    }
                  },
                );
              },
            );
          },
        ),
      ),
      bottomNavigationBar: AppStickyActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (selectionMode)
              TextButton.icon(
                onPressed: () => addAddress(useLocation: true),
                icon: const Icon(Icons.my_location_outlined, size: 18),
                label: const Text('Usar mi ubicación'),
              ),
            if (selectionMode)
              TextButton.icon(
                onPressed: () => addAddress(useMap: true),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Elegir en el mapa'),
              ),
            AppPrimaryButton(
              label: selectionMode ? 'Ingresar dirección' : 'Agregar dirección',
              icon: LucideIcons.plus,
              onPressed: addAddress,
            ),
          ],
        ),
      ),
    );
  }
}
