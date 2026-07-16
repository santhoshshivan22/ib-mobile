import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/comment.dart';
import 'api_client.dart';
import 'me_repository.dart' show apiClientProvider;

/// Wraps the idea comment endpoints — see
/// Feedback_Board/packages/shared/api-contract.md.
class CommentsRepository {
  CommentsRepository(this._client);

  final ApiClient _client;

  /// `GET /api/ideas/:id/comments`, oldest first. Soft-deleted comments come
  /// back with `body: "[comment removed]"` and `deletedAt` set rather than
  /// being omitted, so reply threads stay intact.
  Future<List<Comment>> fetchComments(String ideaId) async {
    final response = await _client.get('/api/ideas/$ideaId/comments');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => Comment.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// `POST /api/ideas/:id/comments`.
  Future<Comment> postComment(String ideaId, String body, {String? parentCommentId}) async {
    final payload = <String, dynamic>{'body': body};
    if (parentCommentId != null) {
      payload['parentCommentId'] = parentCommentId;
    }
    final response = await _client.post('/api/ideas/$ideaId/comments', data: payload);
    return Comment.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  /// `DELETE /api/comments/:id` — soft-delete, only permitted for whoever
  /// `canManageIdea` on the comment's idea (`team_lead` of its team, or any
  /// `company_admin`); the server re-checks this independently regardless of
  /// what the UI shows.
  Future<Comment> deleteComment(String commentId) async {
    final response = await _client.delete('/api/comments/$commentId');
    return Comment.fromJson(response.data['data'] as Map<String, dynamic>);
  }
}

final commentsRepositoryProvider = Provider<CommentsRepository>(
  (ref) => CommentsRepository(ref.watch(apiClientProvider)),
);
