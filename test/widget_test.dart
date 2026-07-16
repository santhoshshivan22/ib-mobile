// Smoke test for the Phase 0 skeleton. IdeaBoardApp boots a real ClerkAuth
// widget that calls out to Clerk on init, so it isn't suitable for a widget
// test without mocking the Clerk config/network layer. This instead
// exercises PendingApprovalScreen, a pure widget with no network
// dependency, to confirm the Riverpod + MaterialApp wiring works.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:idea_board_mobile/features/auth/pending_approval_screen.dart';
import 'package:idea_board_mobile/models/user.dart';

void main() {
  testWidgets('PendingApprovalScreen shows pending copy and a retry button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PendingApprovalScreen(status: ApprovalStatus.pending),
        ),
      ),
    );

    expect(find.text('Your account is pending admin approval.'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
  });

  testWidgets('PendingApprovalScreen shows rejected copy with no retry button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PendingApprovalScreen(status: ApprovalStatus.rejected),
        ),
      ),
    );

    expect(
      find.text('Your signup was not approved. Contact an admin for details.'),
      findsOneWidget,
    );
    expect(find.text('Check again'), findsNothing);
  });
}
