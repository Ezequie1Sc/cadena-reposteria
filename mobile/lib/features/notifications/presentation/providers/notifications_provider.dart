import '../../../auth/presentation/providers/auth_provider.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppNotificationItem extends Equatable {
  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.message,
    required this.createdAt,
    this.orderId,
    this.read = false,
  });

  final String id;
  final String title;
  final String message;
  final DateTime createdAt;
  final int? orderId;
  final bool read;

  AppNotificationItem copyWith({bool? read}) => AppNotificationItem(
        id: id,
        title: title,
        message: message,
        createdAt: createdAt,
        orderId: orderId,
        read: read ?? this.read,
      );

  @override
  List<Object?> get props => [id, title, message, createdAt, orderId, read];
}

/// Centro de eventos locales reales generados por operaciones confirmadas en la app.
/// El backend V3.2 no implementa notificaciones push ni bandeja remota.
final notificationsProvider =
    NotifierProvider<NotificationsNotifier, List<AppNotificationItem>>(
  NotificationsNotifier.new,
);

class NotificationsNotifier extends Notifier<List<AppNotificationItem>> {
  @override
  List<AppNotificationItem> build() {
    ref.watch(authProvider.select((a) => a.profile?.id));
    return const [];
  }

  void recordEvent({
    required String title,
    required String message,
    int? orderId,
  }) {
    final item = AppNotificationItem(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      message: message,
      createdAt: DateTime.now(),
      orderId: orderId,
    );
    state = [item, ...state];
  }

  void markRead(String id) {
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(read: true) else n,
    ];
  }

  void markAllRead() {
    state = [for (final n in state) n.copyWith(read: true)];
  }
}
