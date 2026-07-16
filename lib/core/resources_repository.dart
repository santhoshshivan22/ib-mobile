import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/idea_resource.dart';
import 'api_client.dart';
import 'me_repository.dart';

/// Wraps the idea-research-link endpoints under `/api/ideas/:id/resources`
/// — see Feedback_Board/packages/shared/api-contract.md. Anyone who can view
/// the idea can list; add/delete is submitter-or-`company_admin` for add,
/// and adder-or-`company_admin` for delete, both re-checked independently by
/// the server regardless of client gating.
class ResourcesRepository {
  ResourcesRepository(this._client);

  final ApiClient _client;

  Future<List<IdeaResource>> fetchResources(String ideaId) async {
    final response = await _client.get('/api/ideas/$ideaId/resources');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => IdeaResource.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<IdeaResource> addResource(String ideaId, {required String url, String? label}) async {
    final body = <String, dynamic>{'url': url};
    if (label != null && label.isNotEmpty) body['label'] = label;
    final response = await _client.post('/api/ideas/$ideaId/resources', data: body);
    final data = response.data['data'] as Map<String, dynamic>;
    return IdeaResource.fromJson(data);
  }

  Future<void> deleteResource(String ideaId, String resourceId) async {
    await _client.delete('/api/ideas/$ideaId/resources/$resourceId');
  }
}

final resourcesRepositoryProvider = Provider<ResourcesRepository>(
  (ref) => ResourcesRepository(ref.watch(apiClientProvider)),
);
