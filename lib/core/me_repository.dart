import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user.dart';
import 'api_client.dart';

/// Wraps `GET /api/me` and the profile-mutation endpoints under
/// `/api/me/*` — see Feedback_Board/packages/shared/api-contract.md and
/// server/src/routes/me.routes.ts. `fetchMe` is also how the app detects
/// the approval-gate state (`AppUser.approvalStatus`), same as the web app
/// calling `GET /api/me` right after sign-in.
class MeRepository {
  MeRepository(this._client);

  final ApiClient _client;

  Future<AppUser> fetchMe() async {
    final response = await _client.get('/api/me');
    final data = response.data['data'] as Map<String, dynamic>;
    return AppUser.fromJson(data);
  }

  /// `PUT /api/me/avatar` — `mimeType` must be one of the three the server
  /// allows (PNG/JPEG/WebP) and the decoded `dataBase64` must be <= 2MB;
  /// the server re-validates both regardless of client-side checks.
  Future<AppUser> uploadAvatar(String mimeType, String dataBase64) async {
    final response = await _client.put(
      '/api/me/avatar',
      data: {'mimeType': mimeType, 'dataBase64': dataBase64},
    );
    final data = response.data['data'] as Map<String, dynamic>;
    return AppUser.fromJson(data);
  }

  Future<AppUser> deleteAvatar() async {
    final response = await _client.delete('/api/me/avatar');
    final data = response.data['data'] as Map<String, dynamic>;
    return AppUser.fromJson(data);
  }

  Future<AppUser> updateNotificationPreference(NotificationPreference preference) async {
    final response = await _client.patch(
      '/api/me/notification-preference',
      data: {'notificationPreference': notificationPreferenceToJson(preference)},
    );
    final data = response.data['data'] as Map<String, dynamic>;
    return AppUser.fromJson(data);
  }

  /// `GET /api/users/:id/avatar` — the same endpoint used for every user's
  /// photo on idea cards/comments, called with the caller's own id here.
  /// Returns null when the user has no avatar (404) so callers fall back to
  /// initials, matching web's `fetchAvatarUrl`.
  Future<Uint8List?> fetchAvatarBytes(String userId) async {
    try {
      final response = await _client.getBytes('/api/users/$userId/avatar');
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

final meRepositoryProvider = Provider<MeRepository>(
  (ref) => MeRepository(ref.watch(apiClientProvider)),
);

/// Re-fetch by invalidating this provider (e.g. after approval-status
/// polling, or right after sign-up) rather than caching `AppUser` elsewhere.
final currentUserProvider = FutureProvider<AppUser>((ref) async {
  return ref.watch(meRepositoryProvider).fetchMe();
});

/// Bumped after an avatar upload/delete so [avatarBytesProvider] refetches
/// instead of showing a stale cached image — mirrors web's
/// `CurrentUserContext`'s `avatarVersion`.
final avatarVersionProvider = StateProvider<int>((ref) => 0);

final avatarBytesProvider = FutureProvider.family<Uint8List?, String>((ref, userId) {
  ref.watch(avatarVersionProvider);
  return ref.watch(meRepositoryProvider).fetchAvatarBytes(userId);
});
