// Mirrors the frozen `IdeaMember` contract in
// Feedback_Board/packages/shared/types.ts — a collaborator added to an idea
// via `POST /api/ideas/:id/members` so it can be built together; never
// manages the idea's lifecycle, that stays with the submitter/team_lead/
// company_admin.

class IdeaMember {
  final String userId;
  final String name;
  final String username;
  final bool hasAvatar;
  final String addedBy;
  final DateTime createdAt;

  IdeaMember({
    required this.userId,
    required this.name,
    required this.username,
    required this.hasAvatar,
    required this.addedBy,
    required this.createdAt,
  });

  factory IdeaMember.fromJson(Map<String, dynamic> json) => IdeaMember(
        userId: json['userId'] as String,
        name: json['name'] as String,
        username: json['username'] as String,
        hasAvatar: json['hasAvatar'] as bool,
        addedBy: json['addedBy'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
