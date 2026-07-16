import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/idea_detail/idea_detail_screen.dart';
import 'device_tokens_repository.dart';
import 'navigation.dart';
import 'notifications_repository.dart';

/// PRD §11 Step 3.8: registers this device with FCM and wires it to
/// `POST/DELETE /api/me/device-tokens` (see
/// Backend-Change-Request-Device-Tokens.md), then deep-links a tapped push
/// into the idea it's about via the `ideaId` data field the server attaches
/// in `pushForNotificationSafely`
/// (Feedback_Board/server/src/repositories/notifications.repository.ts).
///
/// A no-op everywhere Firebase isn't configured natively yet (no
/// google-services.json / GoogleService-Info.plist in this checkout) —
/// every entry point here is wrapped so a missing/broken native setup
/// degrades to "no push" rather than crashing app startup.
class PushNotificationsService {
  PushNotificationsService(this._ref);

  final Ref _ref;
  bool _pluginsInitialized = false;
  String? _registeredToken;

  static String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  /// Call once per signed-in session, right after the Clerk token is wired
  /// into `ApiClient` (see auth_gate.dart) — registration needs an
  /// authenticated request. Safe to call on every rebuild: one-time plugin
  /// setup (Firebase init, permission prompt, message listeners) is
  /// internally guarded, and re-registering an already-registered token is
  /// skipped too.
  Future<void> registerForCurrentUser() async {
    if (!_pluginsInitialized) {
      _pluginsInitialized = true;
      try {
        if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      } catch (_) {
        return;
      }

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      messaging.onTokenRefresh.listen(_submitToken);
      // Foreground pushes don't need deep-linking (the user is already in
      // the app) — just refresh so the unread badge/list update immediately
      // instead of waiting for the next 30s notifications poll.
      FirebaseMessaging.onMessage.listen(
        (_) => _ref.read(notificationsControllerProvider.notifier).refresh(),
      );
      FirebaseMessaging.onMessageOpenedApp.listen(_openIdeaFromMessage);
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) _openIdeaFromMessage(initialMessage);
    }

    if (_registeredToken != null) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _submitToken(token);
    } catch (_) {
      // Best-effort — see class doc.
    }
  }

  Future<void> _submitToken(String token) async {
    try {
      await _ref.read(deviceTokensRepositoryProvider).registerToken(token, _platform);
      _registeredToken = token;
    } catch (_) {
      // Best-effort — a failed registration just means no push this
      // session; the next launch or token refresh retries.
    }
  }

  /// Call on sign-out so a stale token doesn't keep receiving another
  /// account's pushes on a shared device.
  Future<void> unregisterCurrentToken() async {
    final token = _registeredToken;
    if (token == null) return;
    _registeredToken = null;
    try {
      await _ref.read(deviceTokensRepositoryProvider).unregisterToken(token);
    } catch (_) {
      // Best-effort — see _submitToken.
    }
  }

  void _openIdeaFromMessage(RemoteMessage message) {
    final ideaId = message.data['ideaId'];
    if (ideaId == null || ideaId.isEmpty) return;
    rootNavigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => IdeaDetailScreen(ideaId: ideaId)),
    );
  }
}

final pushNotificationsServiceProvider = Provider<PushNotificationsService>(
  (ref) => PushNotificationsService(ref),
);
