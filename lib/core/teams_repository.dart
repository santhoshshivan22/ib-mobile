import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/team.dart';
import 'api_client.dart';
import 'me_repository.dart';

/// Wraps `GET /api/teams` — any authenticated user, per api-contract.md.
/// There's no create/edit/delete on mobile — team management is
/// `team_lead`/`company_admin`-only and stays web-only. This only backs the
/// read-only "Team" row on the Profile screen.
class TeamsRepository {
  TeamsRepository(this._client);

  final ApiClient _client;

  Future<List<Team>> fetchTeams() async {
    final response = await _client.get('/api/teams');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => Team.fromJson(e as Map<String, dynamic>)).toList();
  }
}

final teamsRepositoryProvider = Provider<TeamsRepository>(
  (ref) => TeamsRepository(ref.watch(apiClientProvider)),
);

/// Teams rarely change within a session — same rationale as
/// `categoriesProvider` in ideas_repository.dart.
final teamsProvider = FutureProvider<List<Team>>(
  (ref) => ref.watch(teamsRepositoryProvider).fetchTeams(),
);
