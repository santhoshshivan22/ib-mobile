import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'me_repository.dart';

/// Wraps `POST`/`DELETE /api/me/device-tokens` — see
/// Feedback_Board/packages/shared/api-contract.md and
/// server/src/routes/me.routes.ts. Backs push-notification registration
/// (PRD §11 Step 3.8): the server upserts by token, so re-registering the
/// same token on relaunch is always safe.
class DeviceTokensRepository {
  DeviceTokensRepository(this._client);

  final ApiClient _client;

  Future<void> registerToken(String token, String platform) async {
    await _client.post('/api/me/device-tokens', data: {'token': token, 'platform': platform});
  }

  Future<void> unregisterToken(String token) async {
    await _client.delete('/api/me/device-tokens/$token');
  }
}

final deviceTokensRepositoryProvider = Provider<DeviceTokensRepository>(
  (ref) => DeviceTokensRepository(ref.watch(apiClientProvider)),
);
