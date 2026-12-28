import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/repositories/addresses_repository.dart';
import '../../domain/entities/customer_address.dart';

final addressesRepositoryProvider = Provider<AddressesRepository>((ref) {
  return AddressesRepository(ref.watch(dioClientProvider).instance);
});

/// Identidad autenticada a la que pertenecen los domicilios en memoria.
///
/// Combina cuenta y sesión: cerrar sesión, expirar el token o entrar con otra
/// cuenta produce un valor distinto y reconstruye [addressesProvider].
typedef AddressOwner = ({int account, String? session});

final addressOwnerProvider = Provider<AddressOwner?>((ref) {
  final auth = ref.watch(authProvider);
  final id = auth.profile?.id;
  if (!auth.isAuthenticated || id == null) return null;
  return (account: id, session: auth.sessionId);
});

/// Domicilios persistentes del cliente autenticado (GET /mis-domicilios).
///
/// El estado se aísla por [addressOwnerProvider]: sin sesión queda vacío y
/// toda respuesta que llegue después de un cambio de identidad se descarta,
/// de modo que nunca se muestran temporalmente domicilios de otra cuenta.
final addressesProvider =
    AsyncNotifierProvider<AddressesNotifier, List<CustomerAddress>>(
  AddressesNotifier.new,
);

class AddressesNotifier extends AsyncNotifier<List<CustomerAddress>> {
  AddressOwner? _owner;
  int _epoch = 0;

  @override
  Future<List<CustomerAddress>> build() async {
    final owner = ref.watch(addressOwnerProvider);
    _owner = owner;
    final epoch = ++_epoch;
    if (owner == null) return const [];
    final rows = await ref.read(addressesRepositoryProvider).getAddresses();
    _ensureCurrent(owner, epoch);
    return rows;
  }

  bool _isCurrent(AddressOwner? owner, int epoch) =>
      owner != null &&
      owner == _owner &&
      epoch == _epoch &&
      ref.read(addressOwnerProvider) == owner;

  void _ensureCurrent(AddressOwner owner, int epoch) {
    if (!_isCurrent(owner, epoch)) throw const StaleAddressSession();
  }

  Future<void> refresh() async {
    final owner = _owner;
    if (owner == null) {
      state = const AsyncData([]);
      return;
    }
    final epoch = ++_epoch;
    state = const AsyncLoading<List<CustomerAddress>>()
        .copyWithPrevious(state, isRefresh: true);
    final next = await AsyncValue.guard(
      () => ref.read(addressesRepositoryProvider).getAddresses(),
    );
    if (_isCurrent(owner, epoch)) state = next;
  }

  Future<CustomerAddress> save(
    CustomerAddress address, {
    int? editingId,
  }) async {
    final owner = _owner;
    if (owner == null) throw const StaleAddressSession();
    final epoch = _epoch;
    final repo = ref.read(addressesRepositoryProvider);
    final saved = editingId != null
        ? await repo.updateAddress(editingId, address)
        : await repo.createAddress(address);
    _ensureCurrent(owner, epoch);
    await refresh();
    return saved;
  }

  Future<void> remove(int id) async {
    final owner = _owner;
    if (owner == null) throw const StaleAddressSession();
    final epoch = _epoch;
    await ref.read(addressesRepositoryProvider).deleteAddress(id);
    _ensureCurrent(owner, epoch);
    await refresh();
  }

  /// Marca una dirección como principal con un PUT completo de su fila.
  Future<CustomerAddress> makeDefault(CustomerAddress address) =>
      save(address.copyWith(isDefault: true), editingId: address.id);
}

/// La respuesta pertenece a una sesión anterior y se descartó.
class StaleAddressSession implements Exception {
  const StaleAddressSession();
}
