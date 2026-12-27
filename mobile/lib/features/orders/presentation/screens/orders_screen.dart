import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/dialogs/app_dialogs.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/inputs/app_inputs.dart';
import '../../domain/entities/order_tracking.dart';
import '../providers/orders_provider.dart';
import '../widgets/orders_ui.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  /// Filtro de estado por pestaña (conserva la funcionalidad existente).
  final _filters = <int, String?>{0: null, 1: null};

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  FutureProvider<List<OrderTracking>> get _currentProvider =>
      _tabs.index == 0 ? activeOrdersProvider : pastOrdersProvider;

  Future<void> _openFilter() async {
    final orders = ref.read(_currentProvider).valueOrNull ?? const [];
    final statuses = orders.map((o) => o.status).toSet().toList();
    final tab = _tabs.index;
    await AppBottomSheet.show<void>(
      context: context,
      title: 'Filtrar por estado',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final value in <String?>[null, ...statuses])
            AppRadioTile<String?>(
              value: value,
              groupValue: _filters[tab],
              title: value == null ? 'Todos' : orderStatusVisual(value).label,
              onChanged: (v) {
                setState(() => _filters[tab] = v);
                Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    final hasFilter = _filters[_tabs.index] != null;
    return Scaffold(
      backgroundColor: OrderColors.background(context),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                V5Spacing.lg,
                V5Spacing.md,
                V5Spacing.sm,
                V5Spacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Mis pedidos',
                        style: V5Typography.body.copyWith(
                          color: accent,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  Material(
                    color: hasFilter ? accent : OrderColors.surface(context),
                    shape: const CircleBorder(),
                    elevation: hasFilter ? 0 : 1,
                    shadowColor: Colors.black12,
                    child: IconButton(
                      tooltip: 'Filtrar pedidos',
                      onPressed: _openFilter,
                      icon: Icon(
                        LucideIcons.listFilter,
                        size: 19,
                        color: hasFilter ? Colors.white : accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabs,
              labelColor: accent,
              unselectedLabelColor: V5Colors.textSecondary(context),
              labelStyle: V5Typography.body.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: V5Typography.body.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: UnderlineTabIndicator(
                borderSide: BorderSide(color: accent, width: 3),
                borderRadius: BorderRadius.circular(3),
                insets: const EdgeInsets.symmetric(horizontal: V5Spacing.lg),
              ),
              dividerColor: V5Colors.border(context),
              tabs: const [Tab(text: 'En curso'), Tab(text: 'Historial')],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _OrdersTabList(
                    provider: activeOrdersProvider,
                    filter: _filters[0],
                    prominentAction: true,
                    emptyTitle: 'Sin pedidos en curso',
                    emptyMessage:
                        'Cuando realices un pedido podrás seguir cada etapa aquí.',
                  ),
                  _OrdersTabList(
                    provider: pastOrdersProvider,
                    filter: _filters[1],
                    prominentAction: false,
                    emptyTitle: 'Sin pedidos anteriores',
                    emptyMessage:
                        'Aquí aparecerán tus pedidos entregados o cancelados.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrdersTabList extends ConsumerWidget {
  const _OrdersTabList({
    required this.provider,
    required this.filter,
    required this.prominentAction,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final FutureProvider<List<OrderTracking>> provider;
  final String? filter;
  final bool prominentAction;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(provider);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(provider);
        await ref.read(provider.future);
      },
      child: async.when(
        loading: () => const OrdersSkeletonList(),
        error: (err, _) => AppErrorView(
          message: AppErrorView.describe(err),
          onRetry: () => ref.invalidate(provider),
        ),
        data: (orders) {
          final filtered = filter == null
              ? orders
              : orders.where((o) => o.status == filter).toList();
          if (filtered.isEmpty) {
            return ListView(
              padding: EdgeInsets.only(bottom: bottom),
              children: [
                AppEmptyState(
                  icon: LucideIcons.receipt,
                  illustrationAsset: AppAssets.chefEmptyOrders,
                  title: orders.isEmpty ? emptyTitle : 'Sin resultados',
                  message: orders.isEmpty
                      ? emptyMessage
                      : 'No hay pedidos con el estado seleccionado.',
                  actionLabel: orders.isEmpty ? 'Explorar postres' : null,
                  onAction: orders.isEmpty
                      ? () => context.go(AppRoutes.catalog)
                      : null,
                ),
              ],
            );
          }
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(
              V5Spacing.lg,
              V5Spacing.lg,
              V5Spacing.lg,
              V5Spacing.lg + bottom,
            ),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: V5Spacing.md),
            itemBuilder: (_, idx) => OrderSummaryCard(
              order: filtered[idx],
              prominentAction: prominentAction,
              onOpen: () =>
                  context.push(AppRoutes.orderDetail(filtered[idx].orderId)),
            ),
          );
        },
      ),
    );
  }
}

/// Tarjeta comercial compacta de un pedido.
class OrderSummaryCard extends StatelessWidget {
  const OrderSummaryCard({
    super.key,
    required this.order,
    required this.onOpen,
    this.prominentAction = true,
  });

  final OrderTracking order;
  final VoidCallback onOpen;
  final bool prominentAction;

  @override
  Widget build(BuildContext context) {
    final status = orderStatusVisual(order.status, modality: order.modality);
    final payment = paymentStatusVisual(order.paymentStatus);
    final accent = OrderColors.accent(context);
    final muted = V5Colors.textSecondary(context);
    final first = order.items.firstOrNull;
    final others = order.items.length - 1;
    final date = order.history.isEmpty
        ? null
        : DateFormat("d 'de' MMMM, y", 'es_MX')
            .format(order.history.first.createdAt.toLocal());

    return OrderSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    date ?? order.folio,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V5Typography.caption.copyWith(color: muted),
                  ),
                ),
                StatusDot(color: status.color),
                const SizedBox(width: 6),
                Text(
                  status.label,
                  style: V5Typography.caption.copyWith(
                    color: status.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (first != null)
                  OrderProductThumb(productId: first.productId, size: 64)
                else
                  const SizedBox.square(dimension: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        first?.name ?? 'Pedido ${order.folio}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: V5Typography.body.copyWith(
                          color: V5Colors.textPrimary(context),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      if (others > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          others == 1
                              ? 'Y 1 producto más'
                              : 'Y $others productos más',
                          style: V5Typography.caption.copyWith(color: muted),
                        ),
                      ],
                      const SizedBox(height: 4),
                      PriceText(
                        money: order.total,
                        style: V5Typography.body.copyWith(
                          color: accent,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: V5Colors.border(context)),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(modalityIcon(order.modality), size: 15, color: muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    modalityLabel(order.modality),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V5Typography.caption.copyWith(color: muted),
                  ),
                ),
                Text(
                  payment.label,
                  style: V5Typography.caption.copyWith(
                    color: payment.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (prominentAction)
              Material(
                color: V5Colors.burgundy,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(14),
                  child: const SizedBox(
                    height: 46,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Ver seguimiento',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(
                          LucideIcons.arrowRight,
                          size: 16,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              InkWell(
                onTap: onOpen,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Ver seguimiento',
                          style: TextStyle(
                            color: accent,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(LucideIcons.chevronRight, size: 18, color: accent),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
