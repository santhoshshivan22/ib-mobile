// Mirrors the frozen `DirectoryUser` contract in
// Feedback_Board/packages/shared/types.ts — the lightweight name/username/
// avatar-only user list from `GET /api/directory` that backs the
// "add member" search picker (no email/role, unlike admin-only
// `GET /api/users`).

class DirectoryUser {
  final String id;
  final String name;
  final String username;
  final bool hasAvatar;

  DirectoryUser({
    required this.id,
    required this.name,
    required this.username,
    required this.hasAvatar,
  });

  factory DirectoryUser.fromJson(Map<String, dynamic> json) => DirectoryUser(
        id: json['id'] as String,
        name: json['name'] as String,
        username: json['username'] as String,
        hasAvatar: json['hasAvatar'] as bool,
      );
}
