import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../data/repositories/branches_repository.dart';
import '../../domain/entities/branch.dart';

final branchesRepositoryProvider = Provider<BranchesRepository>((ref) {
  return BranchesRepository(ref.watch(dioClientProvider).instance);
});

final branchesProvider = FutureProvider<List<Branch>>((ref) async {
  return ref.watch(branchesRepositoryProvider).getBranches();
});

final selectedBranchIdProvider =
    NotifierProvider<SelectedBranchIdNotifier, int?>(
  SelectedBranchIdNotifier.new,
);

class SelectedBranchIdNotifier extends Notifier<int?> {
  @override
  int? build() {
    return ref.watch(preferencesServiceProvider).selectedBranchId;
  }

  Future<void> select(int branchId) async {
    state = branchId;
    await ref.read(preferencesServiceProvider).setSelectedBranchId(branchId);
  }
}

final activeBranchProvider = Provider<Branch?>((ref) {
  final branches = ref.watch(branchesProvider).valueOrNull ?? const [];
  if (branches.isEmpty) return null;
  final savedId = ref.watch(selectedBranchIdProvider);
  if (savedId != null) {
    for (final b in branches) {
      if (b.id == savedId) return b;
    }
  }
  return branches.first;
});
