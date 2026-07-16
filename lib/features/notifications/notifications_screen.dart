import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notifications_repository.dart';
import '../../models/notification.dart';
import '../idea_detail/idea_detail_screen.dart';

/// Notifications tab (PRD §11 Step 2.7): `GET /api/notifications`,
/// mark-as-read via `PATCH /api/notifications/:id/read`, "mark all read"
/// via `POST /api/notifications/read-all`. The unread badge on the tab
/// icon itself lives in [AppShell], reading the same
/// [notificationsControllerProvider] this screen displays — both consume
/// one shared, polling controller so they never drift out of sync.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              onPressed: controller.markAllAsRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: _buildBody(context, state, controller),
    );
  }

  Widget _buildBody(
    BuildContext context,
    NotificationsState state,
    NotificationsController controller,
  ) {
    if (state.isLoading && state.notifications.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.notifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(state.error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: controller.refresh, child: const Text('Retry')),
          ],
        ),
      );
    }

    if (state.notifications.isEmpty) {
      return RefreshIndicator(
        onRefresh: controller.refresh,
        child: ListView(
          children: const [
            Padding(
              padding: EdgeInsets.only(top: 80),
              child: Center(child: Text("You don't have any notifications yet.")),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.separated(
        itemCount: state.notifications.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final notification = state.notifications[index];
          return _NotificationTile(
            notification: notification,
            onTap: () async {
              await controller.markAsRead(notification.id);
              if (!context.mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => IdeaDetailScreen(ideaId: notification.ideaId),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      onTap: onTap,
      tileColor: notification.isRead ? null : theme.colorScheme.primary.withValues(alpha: 0.06),
      leading: Icon(_iconFor(notification.type), color: theme.colorScheme.primary),
      title: Text(
        notification.message,
        style: notification.isRead ? null : const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(_formatDateTime(notification.createdAt)),
      trailing: notification.isRead
          ? null
          : Icon(Icons.circle, size: 8, color: theme.colorScheme.primary),
    );
  }
}

IconData _iconFor(AppNotificationType type) => switch (type) {
      AppNotificationType.comment => Icons.mode_comment_outlined,
      AppNotificationType.statusChange => Icons.sync_alt,
      AppNotificationType.votedStatusChange => Icons.how_to_vote_outlined,
    };

String _formatDateTime(DateTime date) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final hour24 = date.hour;
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = hour24 < 12 ? 'AM' : 'PM';
  return '${months[date.month - 1]} ${date.day}, ${date.year}, $hour12:$minute $period';
}
