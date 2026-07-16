import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/directory_user.dart';
import '../models/idea_member.dart';
import 'api_client.dart';
import 'me_repository.dart';

/// Wraps the idea-collaborators endpoints under `/api/ideas/:id/members` —
/// see Feedback_Board/packages/shared/api-contract.md. Anyone who can view
/// the idea can list members; add/remove is submitter-or-`company_admin`
/// only, re-checked independently by the server regardless of client gating.
class MembersRepository {
  MembersRepository(this._client);

  final ApiClient _client;

  Future<List<IdeaMember>> fetchMembers(String ideaId) async {
    final response = await _client.get('/api/ideas/$ideaId/members');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => IdeaMember.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<IdeaMember> addMember(String ideaId, String userId) async {
    final response = await _client.post('/api/ideas/$ideaId/members', data: {'userId': userId});
    final data = response.data['data'] as Map<String, dynamic>;
    return IdeaMember.fromJson(data);
  }

  Future<void> removeMember(String ideaId, String userId) async {
    await _client.delete('/api/ideas/$ideaId/members/$userId');
  }
}

/// Wraps `GET /api/directory` — the lightweight name/username/avatar-only
/// user list backing the Members section's "add member" search picker.
class DirectoryRepository {
  DirectoryRepository(this._client);

  final ApiClient _client;

  Future<List<DirectoryUser>> fetchDirectory() async {
    final response = await _client.get('/api/directory');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => DirectoryUser.fromJson(e as Map<String, dynamic>)).toList();
  }
}

final membersRepositoryProvider = Provider<MembersRepository>(
  (ref) => MembersRepository(ref.watch(apiClientProvider)),
);

final directoryRepositoryProvider = Provider<DirectoryRepository>(
  (ref) => DirectoryRepository(ref.watch(apiClientProvider)),
);
