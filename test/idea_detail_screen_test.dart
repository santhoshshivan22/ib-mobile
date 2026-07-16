// IdeaDetailScreen has no single-idea GET to call — it goes through
// IdeasRepository.fetchIdeaById, which reuses GET /api/ideas and looks the
// id up in the (already visibility-filtered) result. These tests fake that
// repository so the three outcomes it can produce — found, not found
// (covers both "doesn't exist" and "a team-scoped idea outside the
// viewer's team"), and a network error — are each deterministic and don't
// require a live backend or two real Clerk accounts. Status changes are
// web-only on mobile (no control on this screen), so there's nothing to
// exercise for that here.

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:idea_board_mobile/core/api_client.dart';
import 'package:idea_board_mobile/core/flags_repository.dart';
import 'package:idea_board_mobile/core/ideas_repository.dart';
import 'package:idea_board_mobile/core/me_repository.dart';
import 'package:idea_board_mobile/features/idea_detail/idea_detail_screen.dart';
import 'package:idea_board_mobile/models/category.dart';
import 'package:idea_board_mobile/models/flag.dart';
import 'package:idea_board_mobile/models/idea.dart';

class _FakeIdeasRepository extends IdeasRepository {
  _FakeIdeasRepository({this.result, this.error}) : super(ApiClient());

  final Idea? result;
  final Object? error;

  @override
  Future<Idea?> fetchIdeaById(String id) async {
    if (error != null) throw error!;
    return result;
  }
}

class _FakeFlagsRepository extends FlagsRepository {
  _FakeFlagsRepository() : super(ApiClient());

  String? lastContentId;

  @override
  Future<Flag> createFlag({
    required FlagContentType contentType,
    required String contentId,
    required String reason,
  }) async {
    lastContentId = contentId;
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

Idea _sampleIdea({String? categoryId}) => Idea(
      id: 'idea-1',
      title: 'Add dark mode',
      description: 'Would love a dark theme for late-night use.',
      status: IdeaStatus.underReview,
      submitterId: 'user-1',
      submitterName: 'Jordan Lee',
      submitterUsername: 'jordan',
      submitterHasAvatar: false,
      voteCount: 7,
      hasVoted: false,
      isOwn: false,
      createdAt: DateTime(2026, 3, 4, 15, 30),
      teamId: 'team-1',
      visibility: IdeaVisibility.team,
      isAnonymous: false,
      categoryId: categoryId,
      commentCount: 2,
      mergedIntoId: null,
      archivedAt: null,
      isCollaborator: false,
    );

Future<void> _pump(
  WidgetTester tester,
  IdeasRepository repo, {
  List<Category>? categories,
  FlagsRepository? flagsRepo,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ideasRepositoryProvider.overrideWithValue(repo),
        categoriesProvider.overrideWith((ref) async => categories ?? const <Category>[]),
        // No test here needs a signed-in user — keep this deterministic
        // ("no signed-in user") rather than letting the real MeRepository
        // hit the network.
        currentUserProvider.overrideWith((ref) async {
          throw Exception('no signed-in user in this test');
        }),
        if (flagsRepo != null) flagsRepositoryProvider.overrideWithValue(flagsRepo),
      ],
      child: const MaterialApp(home: IdeaDetailScreen(ideaId: 'idea-1')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // ApiClient's constructor reads dotenv.env for API_BASE_URL; the fake
  // repository never actually issues a request, but still passes a real
  // ApiClient() to its super constructor, so dotenv needs a loaded (even
  // if empty) environment or that constructor throws.
  setUpAll(() {
    dotenv.testLoad(fileInput: '');
  });

  testWidgets('renders every field when the idea is visible to the viewer', (tester) async {
    final category = Category(id: 'cat-1', name: 'UX', createdAt: DateTime(2026, 1, 1));
    await _pump(
      tester,
      _FakeIdeasRepository(result: _sampleIdea(categoryId: 'cat-1')),
      categories: [category],
    );

    expect(find.text('Add dark mode'), findsOneWidget); // AppBar title
    expect(find.text('Under Review'), findsOneWidget);
    expect(find.text('UX'), findsOneWidget);
    expect(find.text('Team-only'), findsOneWidget);
    expect(
      find.textContaining('by Jordan Lee · Mar 4, 2026, 3:30 PM · 7 votes · 2 comments'),
      findsOneWidget,
    );
    expect(find.text('Would love a dark theme for late-night use.'), findsOneWidget);
  });

  testWidgets('shows a clean not-available state for a 404/not-visible idea', (tester) async {
    await _pump(tester, _FakeIdeasRepository(result: null));

    expect(find.text("This idea isn't available."), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('shows an error state with retry on a network failure', (tester) async {
    await _pump(tester, _FakeIdeasRepository(error: Exception('boom')));

    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('shows a report action for an idea that is not the viewer\'s own', (tester) async {
    await _pump(tester, _FakeIdeasRepository(result: _sampleIdea())); // isOwn: false

    expect(find.byTooltip('Report this idea'), findsOneWidget);
  });

  testWidgets('hides the report action on the viewer\'s own idea', (tester) async {
    final ownIdea = _sampleIdea();
    await _pump(
      tester,
      _FakeIdeasRepository(
        result: Idea(
          id: ownIdea.id,
          title: ownIdea.title,
          description: ownIdea.description,
          status: ownIdea.status,
          submitterId: ownIdea.submitterId,
          submitterName: ownIdea.submitterName,
          submitterUsername: ownIdea.submitterUsername,
          submitterHasAvatar: ownIdea.submitterHasAvatar,
          voteCount: ownIdea.voteCount,
          hasVoted: ownIdea.hasVoted,
          isOwn: true,
          createdAt: ownIdea.createdAt,
          teamId: ownIdea.teamId,
          visibility: ownIdea.visibility,
          isAnonymous: ownIdea.isAnonymous,
          categoryId: ownIdea.categoryId,
          commentCount: ownIdea.commentCount,
          mergedIntoId: ownIdea.mergedIntoId,
          archivedAt: ownIdea.archivedAt,
          isCollaborator: ownIdea.isCollaborator,
        ),
      ),
    );

    expect(find.byTooltip('Report this idea'), findsNothing);
  });

  testWidgets('reporting an idea end-to-end shows the moderators snackbar', (tester) async {
    final flagsRepo = _FakeFlagsRepository();
    await _pump(tester, _FakeIdeasRepository(result: _sampleIdea()), flagsRepo: flagsRepo);

    await tester.tap(find.byTooltip('Report this idea'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
      'This is spam',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Report'));
    await tester.pumpAndSettle();

    expect(flagsRepo.lastContentId, 'idea-1');
    expect(find.text('Reported to moderators.'), findsOneWidget);
  });
}
