// Mirrors the frozen `Comment` contract in
// Feedback_Board/packages/shared/types.ts — keep both in sync by hand,
// this is a separate client, not a generated type.

class Comment {
  final String id;
  final String ideaId;
  final String authorId;
  final String authorName;
  final String? parentCommentId;
  final String body;
  final DateTime createdAt;
  final DateTime? deletedAt;

  Comment({
    required this.id,
    required this.ideaId,
    required this.authorId,
    required this.authorName,
    required this.parentCommentId,
    required this.body,
    required this.createdAt,
    required this.deletedAt,
  });

  factory Comment.fromJson(Map<String, dynamic> json) => Comment(
        id: json['id'] as String,
        ideaId: json['ideaId'] as String,
        authorId: json['authorId'] as String,
        authorName: json['authorName'] as String,
        parentCommentId: json['parentCommentId'] as String?,
        body: json['body'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        deletedAt:
            json['deletedAt'] != null ? DateTime.parse(json['deletedAt'] as String) : null,
      );
}
