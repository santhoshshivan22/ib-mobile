// ProfileScreen's avatar-remove and notification-preference controls go
// through MeRepository, so those are faked here the same way
// new_idea_screen_test.dart fakes IdeasRepository. Name-edit and sign-out
// call ClerkAuth directly (there's no REST endpoint for name — see
// profile_screen.dart's class doc) and require a real ClerkAuth ancestor,
// which widget_test.dart already established isn't safe to boot in a
// widget test without mocking Clerk's network layer — so those two actions
// aren't exercised here, only the REST-backed ones.

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:idea_board_mobile/core/api_client.dart';
import 'package:idea_board_mobile/core/ideas_repository.dart';
import 'package:idea_board_mobile/core/me_repository.dart';
import 'package:idea_board_mobile/core/teams_repository.dart';
import 'package:idea_board_mobile/core/theme_provider.dart';
import 'package:idea_board_mobile/features/profile/profile_screen.dart';
import 'package:idea_board_mobile/models/idea.dart';
import 'package:idea_board_mobile/models/team.dart';
import 'package:idea_board_mobile/models/user.dart';

class _FakeIdeasRepository extends IdeasRepository {
  _FakeIdeasRepository() : super(ApiClient());

  @override
  Future<List<Idea>> fetchIdeas({
    String? search,
    IdeaStatus? status,
    String? categoryId,
    String? teamId,
    String? submitterId,
    IdeaSort sort = IdeaSort.votes,
  }) async =>
      const [];
}

class _FakeTeamsRepository extends TeamsRepository {
  _FakeTeamsRepository() : super(ApiClient());

  @override
  Future<List<Team>> fetchTeams() async => const [];
}

class _FakeMeRepository extends MeRepository {
  _FakeMeRepository(this._user) : super(ApiClient());

  AppUser _user;
  int uploadCount = 0;
  int deleteCount = 0;
  NotificationPreference? lastPreference;
  Object? error;

  @override
  Future<AppUser> fetchMe() async => _user;

  @override
  Future<AppUser> uploadAvatar(String mimeType, String dataBase64) async {
    uploadCount++;
    if (error != null) throw error!;
    _user = _copyWith(hasAvatar: true);
    return _user;
  }

  @override
  Future<AppUser> deleteAvatar() async {
    deleteCount++;
    if (error != null) throw error!;
    _user = _copyWith(hasAvatar: false);
    return _user;
  }

  @override
  Future<AppUser> updateNotificationPreference(NotificationPreference preference) async {
    lastPreference = preference;
    if (error != null) throw error!;
    _user = _copyWith(notificationPreference: preference);
    return _user;
  }

  @override
  Future<Uint8List?> fetchAvatarBytes(String userId) async => null;

  AppUser _copyWith({bool? hasAvatar, NotificationPreference? notificationPreference}) => AppUser(
        id: _user.id,
        clerkId: _user.clerkId,
        username: _user.username,
        email: _user.email,
        name: _user.name,
        role: _user.role,
        teamId: _user.teamId,
        teamIds: _user.teamIds,
        notificationPreference: notificationPreference ?? _user.notificationPreference,
        isRestricted: _user.isRestricted,
        approvalStatus: _user.approvalStatus,
        hasAvatar: hasAvatar ?? _user.hasAvatar,
      );
}

AppUser _fixture({bool hasAvatar = true, NotificationPreference pref = NotificationPreference.immediate}) =>
    AppUser(
      id: 'user-1',
      clerkId: 'clerk-1',
      username: 'jordan',
      email: 'jordan@example.com',
      name: 'Jordan Lee',
      role: Role.member,
      teamId: null,
      teamIds: const [],
      notificationPreference: pref,
      isRestricted: false,
      approvalStatus: ApprovalStatus.approved,
      hasAvatar: hasAvatar,
    );

Future<_FakeMeRepository> _pump(WidgetTester tester, {bool hasAvatar = true}) async {
  final repo = _FakeMeRepository(_fixture(hasAvatar: hasAvatar));
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        meRepositoryProvider.overrideWithValue(repo),
        ideasRepositoryProvider.overrideWithValue(_FakeIdeasRepository()),
        teamsRepositoryProvider.overrideWithValue(_FakeTeamsRepository()),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: ProfileScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: '');
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the signed-in user\'s name and email', (tester) async {
    await _pump(tester);

    expect(find.text('Jordan Lee'), findsOneWidget);
    expect(find.text('jordan@example.com'), findsOneWidget);
  });

  testWidgets('selecting a different notification preference calls the repository', (tester) async {
    final repo = await _pump(tester);

    // Notifications is a tap-to-pick row (opens a bottom sheet), not an
    // always-visible RadioGroup — see profile_screen.dart's class doc. The
    // card is tall enough that the row starts below the default test
    // viewport, so scroll it into view before tapping.
    await tester.ensureVisible(find.text('Immediate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Immediate'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RadioListTile<NotificationPreference>, 'Weekly digest'));
    await tester.pumpAndSettle();

    expect(repo.lastPreference, NotificationPreference.digest);
  });

  testWidgets('tapping Remove deletes the avatar and hides the Remove button', (tester) async {
    final repo = await _pump(tester, hasAvatar: true);
    expect(find.text('Remove'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(repo.deleteCount, 1);
    expect(find.text('Remove'), findsNothing);
    expect(find.text('Add photo'), findsOneWidget);
  });

  testWidgets('shows the server error when removing the avatar fails', (tester) async {
    final repo = await _pump(tester, hasAvatar: true);
    repo.error = DioException(
      requestOptions: RequestOptions(path: '/api/me/avatar'),
      response: Response(
        requestOptions: RequestOptions(path: '/api/me/avatar'),
        statusCode: 500,
        data: {'error': 'Could not remove avatar.'},
      ),
      type: DioExceptionType.badResponse,
    );

    await tester.tap(find.text('Remove'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Could not remove avatar.'), findsOneWidget);
    expect(repo.deleteCount, 1);
  });
}
