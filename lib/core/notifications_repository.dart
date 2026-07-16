import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/notification.dart';
import 'api_client.dart';
import 'me_repository.dart' show apiClientProvider;

/// Wraps `GET/PATCH /api/notifications` + `POST /api/notifications/read-all`
/// — see Feedback_Board/packages/shared/api-contract.md. Notifications
/// themselves are created server-side automatically (status changes on an
/// idea the caller submitted/voted on/commented on) — this repository only
/// ever reads and marks-read, matching web's `NotificationBell`.
class NotificationsRepository {
  NotificationsRepository(this._client);

  final ApiClient _client;

  /// The caller's 100 most recent, newest first — the server doesn't
  /// paginate this endpoint.
  Future<List<AppNotification>> fetchNotifications() async {
    final response = await _client.get('/api/notifications');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => AppNotification.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<AppNotification> markAsRead(String id) async {
    final response = await _client.patch('/api/notifications/$id/read');
    final data = response.data['data'] as Map<String, dynamic>;
    return AppNotification.fromJson(data);
  }

  Future<void> markAllAsRead() async {
    await _client.post('/api/notifications/read-all');
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(apiClientProvider)),
);

class NotificationsState {
  const NotificationsState({
    this.notifications = const [],
    this.isLoading = false,
    this.error,
  });

  final List<AppNotification> notifications;
  final bool isLoading;
  final String? error;

  int get unreadCount => notifications.where((n) => !n.isRead).length;

  NotificationsState copyWith({
    List<AppNotification>? notifications,
    bool? isLoading,
    String? error,
  }) =>
      NotificationsState(
        notifications: notifications ?? this.notifications,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

/// Owns the app-wide notifications list so the unread badge (shown on the
/// shell's tab icon) and the Notifications tab's own list stay in sync
/// without re-fetching independently. Polls every 30s, same interval as
/// web's `NotificationBell` — there's no push/websocket channel for this
/// yet, per the PRD.
class NotificationsController extends StateNotifier<NotificationsState> {
  NotificationsController(this._repository) : super(const NotificationsState()) {
    refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  final NotificationsRepository _repository;
  late final Timer _pollTimer;

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final notifications = await _repository.fetchNotifications();
      state = state.copyWith(notifications: notifications, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: apiErrorMessage(e));
    }
  }

  Future<void> markAsRead(String id) async {
    final index = state.notifications.indexWhere((n) => n.id == id);
    if (index == -1 || state.notifications[index].isRead) return;
    try {
      final updated = await _repository.markAsRead(id);
      final next = [...state.notifications];
      next[index] = updated;
      state = state.copyWith(notifications: next);
    } catch (_) {
      // Best-effort — a failed mark-as-read just leaves the badge as-is;
      // the next poll reconciles.
    }
  }

  Future<void> markAllAsRead() async {
    if (state.notifications.every((n) => n.isRead)) return;
    try {
      await _repository.markAllAsRead();
      state = state.copyWith(
        notifications: [for (final n in state.notifications) n.copyWith(isRead: true)],
      );
    } catch (_) {
      // Best-effort — see markAsRead.
    }
  }

  @override
  void dispose() {
    _pollTimer.cancel();
    super.dispose();
  }
}

final notificationsControllerProvider =
    StateNotifierProvider<NotificationsController, NotificationsState>(
  (ref) => NotificationsController(ref.watch(notificationsRepositoryProvider)),
);
