// showReportIdeaDialog is the shared 🚩 report-idea dialog wired into both
// IdeaCard and IdeaDetailScreen. These tests exercise it directly against a
// faked FlagsRepository so the create round-trip (validation, success pop,
// server-error surfacing) is deterministic and doesn't require a live
// backend or a second Clerk account to view an idea the test account
// doesn't own.

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:idea_board_mobile/core/api_client.dart';
import 'package:idea_board_mobile/core/flags_repository.dart';
import 'package:idea_board_mobile/core/widgets/report_idea_dialog.dart';
import 'package:idea_board_mobile/models/flag.dart';

class _FakeFlagsRepository extends FlagsRepository {
  _FakeFlagsRepository({this.error}) : super(ApiClient());

  final Object? error;

  FlagContentType? lastContentType;
  String? lastContentId;
  String? lastReason;

  @override
  Future<Flag> createFlag({
    required FlagContentType contentType,
    required String contentId,
    required String reason,
  }) async {
    lastContentType = contentType;
    lastContentId = contentId;
    lastReason = reason;
    if (error != null) throw error!;
    return Flag(
      id: 'flag-1',
      contentType: contentType,
      contentId: contentId,
      flaggedBy: 'user-2',
      reason: reason,
      status: FlagStatus.open,
      createdAt: DateTime(2026, 7, 13),
    );
  }
}

/// Holds the eventual `showReportIdeaDialog` result — the dialog is still
/// open when [_openDialog] returns, so the value can't be read until the
/// test has driven the dialog to a close (submit/cancel) itself.
class _DialogResult {
  bool? value;
}

Future<_DialogResult> _openDialog(WidgetTester tester, FlagsRepository repo) async {
  final holder = _DialogResult();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [flagsRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                holder.value = await showReportIdeaDialog(context, 'idea-1');
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return holder;
}

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: '');
  });

  testWidgets('disables Report until a reason is entered', (tester) async {
    final repo = _FakeFlagsRepository();
    await _openDialog(tester, repo);

    final reportButton = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Report'));
    expect(reportButton.onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Spam content');
    await tester.pumpAndSettle();

    final enabledButton = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Report'));
    expect(enabledButton.onPressed, isNotNull);
  });

  testWidgets('submitting creates the flag and pops true', (tester) async {
    final repo = _FakeFlagsRepository();
    final holder = await _openDialog(tester, repo);

    await tester.enterText(find.byType(TextField), 'Spam content');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Report'));
    await tester.pumpAndSettle();

    expect(holder.value, isTrue);
    expect(repo.lastContentType, FlagContentType.idea);
    expect(repo.lastContentId, 'idea-1');
    expect(repo.lastReason, 'Spam content');
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets("surfaces the server's rejection message and stays open on failure", (tester) async {
    final repo = _FakeFlagsRepository(
      error: DioException(
        requestOptions: RequestOptions(path: '/api/flags'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/flags'),
          statusCode: 404,
          data: {'error': 'Content not found.'},
        ),
      ),
    );
    await _openDialog(tester, repo);

    await tester.enterText(find.byType(TextField), 'Spam content');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Report'));
    await tester.pumpAndSettle();

    expect(find.text('Content not found.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('cancelling closes without calling the repository', (tester) async {
    final repo = _FakeFlagsRepository();
    final holder = await _openDialog(tester, repo);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(holder.value, isFalse);
    expect(repo.lastContentId, isNull);
  });
}
