// Mirrors the frozen `Notification`/`NotificationType` contract in
// Feedback_Board/packages/shared/types.ts. Named `AppNotification` (not
// `Notification`) to avoid clashing with Flutter's own `Notification`
// class used by `NotificationListener`.

enum AppNotificationType { statusChange, comment, votedStatusChange }

AppNotificationType appNotificationTypeFromJson(String value) => switch (value) {
      'comment' => AppNotificationType.comment,
      'voted_status_change' => AppNotificationType.votedStatusChange,
      _ => AppNotificationType.statusChange,
    };

class AppNotification {
  final String id;
  final String ideaId;
  final AppNotificationType type;
  final String message;
  final bool isRead;
  final DateTime createdAt;

  AppNotification({
    required this.id,
    required this.ideaId,
    required this.type,
    required this.message,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: json['id'] as String,
        ideaId: json['ideaId'] as String,
        type: appNotificationTypeFromJson(json['type'] as String),
        message: json['message'] as String,
        isRead: json['isRead'] as bool,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  AppNotification copyWith({bool? isRead}) => AppNotification(
        id: id,
        ideaId: ideaId,
        type: type,
        message: message,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );
}
