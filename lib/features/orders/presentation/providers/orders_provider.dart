import '../../../auth/presentation/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/core_providers.dart';
import '../../data/repositories/orders_repository.dart';
import '../../domain/entities/order_tracking.dart';

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  return OrdersRepository(ref.watch(dioClientProvider).instance);
});

final confirmedCancellationsProvider =
    StateProvider<Map<int, OrderTracking>>((ref) {
  ref.watch(authProvider.select((s) => s.profile?.id));
  return {};
});

final activeOrdersProvider = FutureProvider<List<OrderTracking>>((ref) async {
  ref.watch(authProvider.select((s) => s.profile?.id));
  final cancelled = ref.watch(confirmedCancellationsProvider);
  final rows = await ref
      .watch(ordersRepositoryProvider)
      .getMobileOrders(activeOnly: true);
  return rows
      .where(
        (o) =>
            o.status != 'CANCELADO' &&
            o.status != 'ENTREGADO' &&
            !cancelled.containsKey(o.orderId),
      )
      .toList();
});

final pastOrdersProvider = FutureProvider<List<OrderTracking>>((ref) async {
  ref.watch(authProvider.select((s) => s.profile?.id));
  final cancelled = ref.watch(confirmedCancellationsProvider);
  final rows = await ref
      .watch(ordersRepositoryProvider)
      .getMobileOrders(activeOnly: false);
  return <int, OrderTracking>{
    ...cancelled,
    for (final row in rows)
      if (row.status == 'CANCELADO' || row.status == 'ENTREGADO')
        row.orderId: row,
  }.values.toList();
});

final orderTrackingProvider =
    FutureProvider.family<OrderTracking, int>((ref, orderId) async {
  ref.watch(authProvider.select((s) => s.profile?.id));
  final cancellation =
      ref.watch(confirmedCancellationsProvider.select((rows) => rows[orderId]));
  final row =
      await ref.watch(ordersRepositoryProvider).getOrderTracking(orderId);
  if (cancellation == null || row.status == 'CANCELADO') return row;
  return row.withConfirmedCancellation(
    cancellation.history
        .where((e) => e.status == 'CANCELADO')
        .firstOrNull
        ?.createdAt,
  );
});

final ticketDetailProvider =
    FutureProvider.family<TicketRecord, int>((ref, ticketId) {
  ref.watch(authProvider.select((s) => s.profile?.id));
  return ref.watch(ordersRepositoryProvider).getTicket(ticketId);
});
