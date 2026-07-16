// Mirrors the frozen `IdeaResource` contract in
// Feedback_Board/packages/shared/types.ts — supporting research (links to
// docs, prior art, etc.) an idea's submitter attaches, separate from the
// full-file `IdeaDocument` attachments.

class IdeaResource {
  final String id;
  final String ideaId;
  final String addedBy;
  final String addedByName;
  final String url;
  final String? label;
  final DateTime createdAt;

  IdeaResource({
    required this.id,
    required this.ideaId,
    required this.addedBy,
    required this.addedByName,
    required this.url,
    required this.label,
    required this.createdAt,
  });

  factory IdeaResource.fromJson(Map<String, dynamic> json) => IdeaResource(
        id: json['id'] as String,
        ideaId: json['ideaId'] as String,
        addedBy: json['addedBy'] as String,
        addedByName: json['addedByName'] as String,
        url: json['url'] as String,
        label: json['label'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
