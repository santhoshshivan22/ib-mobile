import 'idea.dart';

/// Mirrors the frozen `DuplicateCandidate` contract in
/// Feedback_Board/packages/shared/types.ts — the wrapper shape returned by
/// `POST /api/ideas/check-duplicates` (each match plus its trigram
/// similarity score).
class DuplicateCandidate {
  final Idea idea;
  final double similarity;

  DuplicateCandidate({required this.idea, required this.similarity});

  factory DuplicateCandidate.fromJson(Map<String, dynamic> json) => DuplicateCandidate(
        idea: Idea.fromJson(json['idea'] as Map<String, dynamic>),
        similarity: (json['similarity'] as num).toDouble(),
      );
}
