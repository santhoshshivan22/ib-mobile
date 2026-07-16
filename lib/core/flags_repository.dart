import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/flag.dart';
import 'api_client.dart';
import 'me_repository.dart' show apiClientProvider;

/// Wraps `POST /api/flags` — see
/// Feedback_Board/packages/shared/api-contract.md. The moderation-queue side
/// (`GET/PATCH /api/flags/...`) is `team_lead`/`company_admin`-only and stays
/// web-only per the mobile PRD's §7/§8.6 decision, so this repository only
/// ever creates a flag — it never lists or resolves one.
class FlagsRepository {
  FlagsRepository(this._client);

  final ApiClient _client;

  /// 404s if `contentId` doesn't exist or isn't visible to the caller.
  Future<Flag> createFlag({
    required FlagContentType contentType,
    required String contentId,
    required String reason,
  }) async {
    final response = await _client.post(
      '/api/flags',
      data: {
        'contentType': flagContentTypeToJson(contentType),
        'contentId': contentId,
        'reason': reason,
      },
    );
    return Flag.fromJson(response.data['data'] as Map<String, dynamic>);
  }
}

final flagsRepositoryProvider = Provider<FlagsRepository>(
  (ref) => FlagsRepository(ref.watch(apiClientProvider)),
);
