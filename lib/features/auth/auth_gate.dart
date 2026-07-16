import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/me_repository.dart';
import '../../core/push_notifications_service.dart';
import '../../models/user.dart';
import '../shell/app_shell.dart';
import 'auth_screen.dart';
import 'pending_approval_screen.dart';

/// Implements the flow diagram in §6 of Idea-Board-Mobile-PRD.md:
///
///   no Clerk session   -> AuthScreen (custom sign-in/sign-up, parity with
///                         web/src/pages/SignIn.tsx and SignUp.tsx)
///   session, pending   -> PendingApprovalScreen
///   session, rejected  -> PendingApprovalScreen (rejected copy)
///   session, approved  -> AppShell
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ClerkAuthBuilder(
      signedInBuilder: (context, authState) {
        // Wire the session token into ApiClient exactly once per sign-in,
        // so every request after this carries `Authorization: Bearer <jwt>`
        // (server/src/middleware/requireAuth.ts expects exactly that).
        ref.read(apiClientProvider).setTokenProvider(
              () async => (await authState.sessionToken()).jwt,
            );

        final meAsync = ref.watch(currentUserProvider);
        return meAsync.when(
          data: (user) => switch (user.approvalStatus) {
            ApprovalStatus.approved => _ApprovedShell(),
            _ => PendingApprovalScreen(status: user.approvalStatus),
          },
          loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (err, _) => Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Could not load your profile: $err'),
                  TextButton(
                    onPressed: () => ref.invalidate(currentUserProvider),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      signedOutBuilder: (context, authState) => const AuthScreen(),
    );
  }
}

/// Registers this device for push (fire-and-forget, internally idempotent —
/// see [PushNotificationsService.registerForCurrentUser]) once the user is
/// actually approved, then shows the real app shell.
class _ApprovedShell extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.read(pushNotificationsServiceProvider).registerForCurrentUser();
    return const AppShell();
  }
}
