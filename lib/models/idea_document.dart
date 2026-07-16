// Mirrors the frozen `IdeaDocument` contract in
// Feedback_Board/packages/shared/types.ts — the full write-up an idea's
// submitter can attach as a real file, distinct from the short
// `Idea.description` summary. Metadata only; file bytes come from the
// separate `GET .../:documentId/download` endpoint, never inlined here.

class IdeaDocument {
  final String id;
  final String ideaId;
  final String uploadedBy;
  final String uploadedByName;
  final String filename;
  final String mimeType;
  final int sizeBytes;
  final DateTime createdAt;

  IdeaDocument({
    required this.id,
    required this.ideaId,
    required this.uploadedBy,
    required this.uploadedByName,
    required this.filename,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
  });

  factory IdeaDocument.fromJson(Map<String, dynamic> json) => IdeaDocument(
        id: json['id'] as String,
        ideaId: json['ideaId'] as String,
        uploadedBy: json['uploadedBy'] as String,
        uploadedByName: json['uploadedByName'] as String,
        filename: json['filename'] as String,
        mimeType: json['mimeType'] as String,
        sizeBytes: json['sizeBytes'] as int,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
