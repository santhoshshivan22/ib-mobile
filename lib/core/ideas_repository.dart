import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/category.dart';
import '../models/duplicate_candidate.dart';
import '../models/idea.dart';
import 'api_client.dart';
import 'me_repository.dart';

/// Wraps `GET /api/ideas` — see
/// Feedback_Board/packages/shared/api-contract.md. The endpoint only
/// supports `search`/`status`/`categoryId`/`teamId`/`submitterId`/`sort`
/// query params — no `page`/`limit` — so it always returns the full
/// filtered list; there is nothing for the Board screen to paginate,
/// only pull-to-refresh.
class IdeasRepository {
  IdeasRepository(this._client);

  final ApiClient _client;

  Future<List<Idea>> fetchIdeas({
    String? search,
    IdeaStatus? status,
    String? categoryId,
    String? teamId,
    String? submitterId,
    IdeaSort sort = IdeaSort.votes,
  }) async {
    final query = <String, dynamic>{'sort': ideaSortToJson(sort)};
    if (search != null && search.isNotEmpty) query['search'] = search;
    if (status != null) query['status'] = ideaStatusToJson(status);
    if (categoryId != null && categoryId.isNotEmpty) query['categoryId'] = categoryId;
    if (teamId != null && teamId.isNotEmpty) query['teamId'] = teamId;
    if (submitterId != null && submitterId.isNotEmpty) query['submitterId'] = submitterId;

    final response = await _client.get('/api/ideas', query: query);
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => Idea.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// api-contract.md has no single-idea GET — `GET /api/ideas` already
  /// scopes its results to what's visible to the caller, so the detail
  /// screen finds its idea in that same filtered list. An id absent from
  /// the list means "doesn't exist" and "not visible to this user" collapse
  /// into the same outcome, exactly as the 404 the contract documents for
  /// every other `:id` endpoint. Returns `null` for that not-found case.
  Future<Idea?> fetchIdeaById(String id) async {
    final ideas = await fetchIdeas();
    for (final idea in ideas) {
      if (idea.id == id) return idea;
    }
    return null;
  }

  /// Wraps `POST /api/ideas`. `teamId` only matters when `visibility` is
  /// `IdeaVisibility.team` — omit it (or pass `null`/empty) to let the
  /// server default to the first team in `User.teamIds`; pass it explicitly
  /// when the caller belongs to more than one team and the form lets them
  /// pick which one to post into, mirroring
  /// `web/src/components/AddIdeaModal.tsx`'s team selector.
  Future<Idea> createIdea({
    required String title,
    String? description,
    IdeaVisibility visibility = IdeaVisibility.company,
    String? categoryId,
    bool isAnonymous = false,
    String? teamId,
  }) async {
    final body = <String, dynamic>{
      'title': title,
      'visibility': ideaVisibilityToJson(visibility),
      'isAnonymous': isAnonymous,
    };
    if (description != null && description.isNotEmpty) {
      body['description'] = description;
    }
    if (categoryId != null) {
      body['categoryId'] = categoryId;
    }
    if (teamId != null && teamId.isNotEmpty) {
      body['teamId'] = teamId;
    }

    final response = await _client.post('/api/ideas', data: body);
    final data = response.data['data'] as Map<String, dynamic>;
    return Idea.fromJson(data);
  }

  /// Wraps `POST /api/ideas/check-duplicates` — call with the entered title
  /// before the real `createIdea` so the caller can offer "upvote this
  /// instead" on any similar existing idea rather than creating a near-dup.
  /// Matches are already scoped to what's visible to the caller and
  /// anonymous-masked the same way `GET /api/ideas` is server-side.
  Future<List<DuplicateCandidate>> checkDuplicates(String title) async {
    final response = await _client.post('/api/ideas/check-duplicates', data: {'title': title});
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => DuplicateCandidate.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// `PATCH /api/ideas/:id/status` deliberately has no wrapper here — status
  /// changes are web-only on mobile, so there's no caller for it client-side.
  ///
  /// Wraps `POST /api/ideas/:id/vote`. No request body — the server infers
  /// the caller from the auth token and rejects self-votes / duplicate votes
  /// with its own message (see api-contract.md), which callers should
  /// surface verbatim via [apiErrorMessage] rather than a generic one.
  Future<Idea> voteIdea(String id) async {
    final response = await _client.post('/api/ideas/$id/vote');
    final data = response.data['data'] as Map<String, dynamic>;
    return Idea.fromJson(data);
  }
}

/// Wraps `GET /api/categories`, used to populate the Board's category
/// filter (and the "New Idea" form's category dropdown). There is no
/// create/edit/delete endpoint exposed on mobile — category management is
/// `team_lead`/`company_admin`-only and stays web-only.
class CategoriesRepository {
  CategoriesRepository(this._client);

  final ApiClient _client;

  Future<List<Category>> fetchCategories() async {
    final response = await _client.get('/api/categories');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => Category.fromJson(e as Map<String, dynamic>)).toList();
  }
}

final ideasRepositoryProvider = Provider<IdeasRepository>(
  (ref) => IdeasRepository(ref.watch(apiClientProvider)),
);

final categoriesRepositoryProvider = Provider<CategoriesRepository>(
  (ref) => CategoriesRepository(ref.watch(apiClientProvider)),
);

/// Categories rarely change within a session — a plain `FutureProvider`
/// (fetched once, invalidate to refresh) is enough, same as `teams`/
/// `categories` on the web Board page.
final categoriesProvider = FutureProvider<List<Category>>(
  (ref) => ref.watch(categoriesRepositoryProvider).fetchCategories(),
);
