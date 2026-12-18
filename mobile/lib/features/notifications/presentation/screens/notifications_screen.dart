import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme_extensions.dart';
import '../../../../core/utils/date_formatters.dart';
import '../../../../shared/widgets/cards/app_cards.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/navigation/app_navigation.dart';
import '../providers/notifications_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppHeader(
        title: 'Notificaciones',
        actions: [
          if (items.any((n) => !n.read))
            TextButton(
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllRead(),
              child: const Text('Marcar leídas'),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.dulce.creamSurface,
                borderRadius: AppRadius.borderMd,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.bellOff,
                    size: 16,
                    color: context.dulce.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Actividad de esta cuenta en el dispositivo.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const AppEmptyState(
                    icon: LucideIcons.bell,
                    title: 'Sin notificaciones recientes',
                    message:
                        'Aquí verás avisos cuando registres pedidos, comprobantes SPEI o cancelaciones.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    itemCount: items.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, idx) {
                      final n = items[idx];
                      return NotificationCard(
                        title: n.title,
                        message: n.message,
                        timestampLabel:
                            AppDateFormatters.shortDateTime(n.createdAt),
                        icon: LucideIcons.receipt,
                        unread: !n.read,
                        onTap: () {
                          ref
                              .read(notificationsProvider.notifier)
                              .markRead(n.id);
                          if (n.orderId != null) {
                            context.push(AppRoutes.orderDetail(n.orderId!));
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
