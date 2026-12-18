import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../data/repositories/addresses_repository.dart';
import '../../domain/entities/customer_address.dart';

final addressesRepositoryProvider = Provider<AddressesRepository>((ref) {
  return AddressesRepository(ref.watch(dioClientProvider).instance);
});

final addressesProvider =
    AsyncNotifierProvider<AddressesNotifier, List<CustomerAddress>>(
  AddressesNotifier.new,
);

class AddressesNotifier extends AsyncNotifier<List<CustomerAddress>> {
  @override
  Future<List<CustomerAddress>> build() {
    return ref.watch(addressesRepositoryProvider).getAddresses();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(addressesRepositoryProvider).getAddresses(),
    );
  }

  Future<CustomerAddress> save(
    CustomerAddress address, {
    int? editingId,
  }) async {
    final repo = ref.read(addressesRepositoryProvider);
    final saved = editingId != null
        ? await repo.updateAddress(editingId, address)
        : await repo.createAddress(address);
    await refresh();
    return saved;
  }

  Future<void> remove(int id) async {
    await ref.read(addressesRepositoryProvider).deleteAddress(id);
    await refresh();
  }
}
