import '../../../payments/data/commercial_payment.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../data/repositories/checkout_repository.dart';

final checkoutRepositoryProvider = Provider<CheckoutRepository>((ref) {
  return CheckoutRepository(ref.watch(dioClientProvider).instance);
});

final purchaseJournalProvider = Provider.family<PurchaseJournal, int>(
  (ref, account) =>
      PurchaseJournal(ref.watch(secureStorageServiceProvider), account),
);
final transferInstructionsProvider =
    Provider<TransferInstructions>((ref) => TransferInstructions.configured);
