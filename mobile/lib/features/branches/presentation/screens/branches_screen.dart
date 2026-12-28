import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../shared/widgets/cards/app_cards.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../providers/branches_provider.dart';

class BranchesScreen extends ConsumerStatefulWidget {
  const BranchesScreen({super.key});

  @override
  ConsumerState<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends ConsumerState<BranchesScreen> {
  int? draft;
  bool saving = false;
  @override
  Widget build(BuildContext context) {
    final branchesAsync = ref.watch(branchesProvider);
    final activeBranch = ref.watch(activeBranchProvider);

    final id = draft ?? activeBranch?.id;
    final selected = branchesAsync.valueOrNull
        ?.where((b) => b.active && b.id == id)
        .firstOrNull;
    return Scaffold(
      bottomNavigationBar: selected == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setState(() => saving = true);
                          try {
                            await ref
                                .read(selectedBranchIdProvider.notifier)
                                .select(selected.id);
                            if (context.mounted) {
                              Navigator.pop(context, selected.id);
                            }
                          } finally {
                            if (mounted) setState(() => saving = false);
                          }
                        },
                  child: const Text('Confirmar sucursal'),
                ),
              ),
            ),
      appBar: const AppHeader(title: 'Seleccionar sucursal'),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(branchesProvider),
        child: branchesAsync.when(
          loading: () => const BranchListSkeleton(),
          error: (err, _) => AppErrorView(
            message: AppErrorView.describe(err),
            onRetry: () => ref.invalidate(branchesProvider),
          ),
          data: (branches) {
            if (branches.isEmpty) {
              return const AppEmptyState(
                icon: LucideIcons.store,
                title: 'Sin sucursales activas',
                message:
                    'Por el momento no encontramos sucursales disponibles.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: branches.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.md),
              itemBuilder: (_, idx) {
                final b = branches[idx];
                return BranchCard(
                  name: b.name,
                  address: b.fullAddress,
                  phone: b.phone,
                  selected: id == b.id,
                  onTap: !b.active || saving
                      ? null
                      : () => setState(() => draft = b.id),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
