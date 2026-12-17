import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_shadows.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../../../shared/widgets/cards/app_cards.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../domain/entities/order_tracking.dart';
import '../providers/orders_provider.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mis pedidos'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Container(
                height: 48,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: AppRadius.borderPill,
                  border: Border.all(color: context.dulce.border),
                  boxShadow:
                      isDark ? AppShadows.cardDark : AppShadows.cardLight,
                ),
                child: TabBar(
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: cs.primary,
                    borderRadius: AppRadius.borderPill,
                  ),
                  labelColor: cs.onPrimary,
                  unselectedLabelColor: cs.primary,
                  labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                  unselectedLabelStyle:
                      Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                  tabs: const [
                    Tab(text: 'Activos'),
                    Tab(text: 'Anteriores'),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _OrdersTabList(
              provider: activeOrdersProvider,
              emptyTitle: 'Sin pedidos activos',
              emptyMessage:
                  'Cuando realices un pedido podrás seguir cada etapa aquí.',
            ),
            _OrdersTabList(
              provider: pastOrdersProvider,
              emptyTitle: 'Sin pedidos anteriores',
              emptyMessage:
                  'Aquí aparecerán tus pedidos entregados o cancelados.',
            ),
          ],
        ),
      ),
    );
  }
}

class _OrdersTabList extends ConsumerStatefulWidget {
  const _OrdersTabList({
    required this.provider,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final FutureProvider<List<OrderTracking>> provider;
  final String emptyTitle;
  final String emptyMessage;

  @override
  ConsumerState<_OrdersTabList> createState() => _OrdersTabListState();
}

class _OrdersTabListState extends ConsumerState<_OrdersTabList> {
  String? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(widget.provider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(widget.provider);
        await ref.read(widget.provider.future);
      },
      child: async.when(
        loading: () => const OrderSkeleton(),
        error: (err, _) => AppErrorView(
          message: AppErrorView.describe(err),
          onRetry: () => ref.invalidate(widget.provider),
        ),
        data: (orders) {
          if (orders.isEmpty) {
            return AppEmptyState(
              icon: LucideIcons.receipt,
              illustrationAsset: AppAssets.chefEmptyOrders,
              title: widget.emptyTitle,
              message: widget.emptyMessage,
              actionLabel: 'Explorar postres',
              onAction: () => context.go(AppRoutes.catalog),
            );
          }

          final statuses = orders.map((o) => o.status).toSet().toList();
          final filtered = _statusFilter == null
              ? orders
              : orders.where((o) => o.status == _statusFilter).toList();

          return Column(
            children: [
              if (statuses.length > 1)
                SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      0,
                    ),
                    children: [
                      CategoryCard(
                        label: 'Todos',
                        selected: _statusFilter == null,
                        onTap: () => setState(() => _statusFilter = null),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      for (final st in statuses) ...[
                        CategoryCard(
                          label: st.replaceAll('_', ' '),
                          selected: _statusFilter == st,
                          onTap: () => setState(() => _statusFilter = st),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                    ],
                  ),
                ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (_, idx) {
                    final o = filtered[idx];
                    return OrderCard(
                      folio: o.folio,
                      dateLabel: o.history.isEmpty
                          ? null
                          : AppDateFormatters.shortDate(
                              o.history.first.createdAt,
                            ),
                      status: o.status,
                      paymentStatus: o.paymentStatus,
                      modality: o.modality,
                      total: o.total,
                      itemCount: o.items.fold(0, (sum, i) => sum + i.quantity),
                      onTap: () =>
                          context.push(AppRoutes.orderDetail(o.orderId)),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
