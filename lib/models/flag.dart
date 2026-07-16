// Mirrors the frozen `Flag` contract in
// Feedback_Board/packages/shared/types.ts — keep both in sync by hand,
// this is a separate client, not a generated type. Only the create path
// (`POST /api/flags`) is used on mobile — the moderation queue
// (`GET/PATCH /api/flags/...`, team_lead/company_admin-only) stays web-only
// per the mobile PRD's §7/§8.6 decision.

enum FlagContentType { idea, comment }

enum FlagStatus { open, dismissed, removed }

FlagContentType flagContentTypeFromJson(String value) =>
    value == 'comment' ? FlagContentType.comment : FlagContentType.idea;

String flagContentTypeToJson(FlagContentType type) =>
    type == FlagContentType.comment ? 'comment' : 'idea';

FlagStatus flagStatusFromJson(String value) => switch (value) {
      'dismissed' => FlagStatus.dismissed,
      'removed' => FlagStatus.removed,
      _ => FlagStatus.open,
    };

class Flag {
  final String id;
  final FlagContentType contentType;
  final String contentId;
  final String flaggedBy;
  final String reason;
  final FlagStatus status;
  final DateTime createdAt;

  Flag({
    required this.id,
    required this.contentType,
    required this.contentId,
    required this.flaggedBy,
    required this.reason,
    required this.status,
    required this.createdAt,
  });

  factory Flag.fromJson(Map<String, dynamic> json) => Flag(
        id: json['id'] as String,
        contentType: flagContentTypeFromJson(json['contentType'] as String),
        contentId: json['contentId'] as String,
        flaggedBy: json['flaggedBy'] as String,
        reason: json['reason'] as String,
        status: flagStatusFromJson(json['status'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
