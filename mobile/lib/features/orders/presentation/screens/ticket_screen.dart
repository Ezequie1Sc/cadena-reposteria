import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../providers/orders_provider.dart';

class TicketScreen extends ConsumerWidget {
  const TicketScreen({super.key, required this.ticketId});
  final int ticketId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ticketDetailProvider(ticketId));

    return Scaffold(
      appBar: const AppHeader(title: 'Ticket comercial'),
      body: async.when(
        loading: () => const Center(child: AppLoadingIndicator()),
        error: (err, _) => AppErrorView(
          message: AppErrorView.describe(err),
          onRetry: () => ref.invalidate(ticketDetailProvider(ticketId)),
        ),
        data: (ticket) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: context.dulce.creamSurface,
                    borderRadius: AppRadius.borderXl,
                    border: Border.all(color: context.dulce.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.receipt,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Ticket ${ticket.ticketNumber}',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text('Sucursal: ${ticket.branchName}'),
                      const SizedBox(height: 4),
                      Text(
                        'Fecha: ${AppDateFormatters.shortDateTime(ticket.issuedAt)}',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      OverflowBar(
                        alignment: MainAxisAlignment.spaceBetween,
                        spacing: AppSpacing.sm,
                        overflowSpacing: AppSpacing.sm,
                        children: [
                          const Text('Total'),
                          PriceText(
                            money: ticket.total,
                            includeCurrencyCode: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      PaymentStatusBadge(
                        status: ticket.paid ? 'APROBADO' : 'PENDIENTE',
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                        child: Divider(),
                      ),
                      Text(
                        ticket.notice,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
