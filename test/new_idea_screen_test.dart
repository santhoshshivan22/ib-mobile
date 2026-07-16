// NewIdeaScreen posts to IdeasRepository.createIdea, after first checking
// IdeasRepository.checkDuplicates, and — for field-for-field parity with
// web's AddIdeaModal.tsx — requires Title, Description, and Document, then
// attaches the picked document and any staged collaborators via
// DocumentsRepository/MembersRepository once the idea has an id. These tests
// fake all four repositories (plus TeamsRepository/DirectoryRepository/
// currentUserProvider and the file_picker platform channel) so every path —
// validation, the happy path (including team selection and staged members),
// non-fatal document/member failures, the duplicate-match detour, and a
// server-side 400 — is deterministic without a live backend, real files, or
// a native file picker.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:idea_board_mobile/core/api_client.dart';
import 'package:idea_board_mobile/core/documents_repository.dart';
import 'package:idea_board_mobile/core/ideas_repository.dart';
import 'package:idea_board_mobile/core/me_repository.dart';
import 'package:idea_board_mobile/core/members_repository.dart';
import 'package:idea_board_mobile/core/teams_repository.dart';
import 'package:idea_board_mobile/features/board/new_idea_screen.dart';
import 'package:idea_board_mobile/models/category.dart';
import 'package:idea_board_mobile/models/directory_user.dart';
import 'package:idea_board_mobile/models/duplicate_candidate.dart';
import 'package:idea_board_mobile/models/idea.dart';
import 'package:idea_board_mobile/models/idea_document.dart';
import 'package:idea_board_mobile/models/idea_member.dart';
import 'package:idea_board_mobile/models/team.dart';
import 'package:idea_board_mobile/models/user.dart';

Idea _sampleIdea({
  String id = 'idea-new',
  required String title,
  String? description,
  IdeaVisibility visibility = IdeaVisibility.company,
  String? categoryId,
  bool isAnonymous = false,
  int voteCount = 0,
}) =>
    Idea(
      id: id,
      title: title,
      description: description ?? '',
      status: IdeaStatus.submitted,
      submitterId: 'user-1',
      submitterName: 'Jordan Lee',
      submitterUsername: 'jordan',
      submitterHasAvatar: false,
      voteCount: voteCount,
      hasVoted: false,
      isOwn: true,
      createdAt: DateTime(2026, 3, 4),
      teamId: null,
      visibility: visibility,
      isAnonymous: isAnonymous,
      categoryId: categoryId,
      commentCount: 0,
      mergedIntoId: null,
      archivedAt: null,
      isCollaborator: false,
    );

AppUser _sampleUser({String id = 'user-1', List<String> teamIds = const []}) => AppUser(
      id: id,
      clerkId: 'clerk-1',
      username: 'jordan',
      email: 'jordan@example.com',
      name: 'Jordan Lee',
      role: Role.member,
      teamId: teamIds.isNotEmpty ? teamIds.first : null,
      teamIds: teamIds,
      notificationPreference: NotificationPreference.immediate,
      isRestricted: false,
      approvalStatus: ApprovalStatus.approved,
      hasAvatar: false,
    );

class _FakeIdeasRepository extends IdeasRepository {
  _FakeIdeasRepository({this.error, this.duplicates}) : super(ApiClient());

  final Object? error;
  final List<DuplicateCandidate>? duplicates;

  int callCount = 0;
  String? lastTitle;
  String? lastDescription;
  IdeaVisibility? lastVisibility;
  String? lastCategoryId;
  bool? lastIsAnonymous;
  String? lastTeamId;

  int duplicateCheckCallCount = 0;
  int voteCallCount = 0;
  String? lastVotedId;

  @override
  Future<List<DuplicateCandidate>> checkDuplicates(String title) async {
    duplicateCheckCallCount++;
    return duplicates ?? const [];
  }

  @override
  Future<Idea> createIdea({
    required String title,
    String? description,
    IdeaVisibility visibility = IdeaVisibility.company,
    String? categoryId,
    bool isAnonymous = false,
    String? teamId,
  }) async {
    callCount++;
    lastTitle = title;
    lastDescription = description;
    lastVisibility = visibility;
    lastCategoryId = categoryId;
    lastIsAnonymous = isAnonymous;
    lastTeamId = teamId;
    if (error != null) throw error!;
    return _sampleIdea(
      title: title,
      description: description,
      visibility: visibility,
      categoryId: categoryId,
      isAnonymous: isAnonymous,
    );
  }

  @override
  Future<Idea> voteIdea(String id) async {
    voteCallCount++;
    lastVotedId = id;
    if (error != null) throw error!;
    return _sampleIdea(id: id, title: 'existing idea', voteCount: 1);
  }
}

class _FakeDocumentsRepository extends DocumentsRepository {
  _FakeDocumentsRepository({this.error}) : super(ApiClient());

  final Object? error;

  int callCount = 0;
  String? lastIdeaId;
  String? lastFilename;
  String? lastMimeType;
  String? lastDataBase64;

  @override
  Future<IdeaDocument> uploadDocument(
    String ideaId, {
    required String filename,
    required String mimeType,
    required String dataBase64,
  }) async {
    callCount++;
    lastIdeaId = ideaId;
    lastFilename = filename;
    lastMimeType = mimeType;
    lastDataBase64 = dataBase64;
    if (error != null) throw error!;
    return IdeaDocument(
      id: 'doc-1',
      ideaId: ideaId,
      uploadedBy: 'user-1',
      uploadedByName: 'Jordan Lee',
      filename: filename,
      mimeType: mimeType,
      sizeBytes: dataBase64.length,
      createdAt: DateTime(2026, 7, 14),
    );
  }
}

class _FakeMembersRepository extends MembersRepository {
  _FakeMembersRepository({this.error}) : super(ApiClient());

  final Object? error;

  final List<String> addedUserIds = [];
  String? lastIdeaId;

  @override
  Future<IdeaMember> addMember(String ideaId, String userId) async {
    lastIdeaId = ideaId;
    addedUserIds.add(userId);
    if (error != null) throw error!;
    return IdeaMember(
      userId: userId,
      name: 'Added User',
      username: 'added',
      hasAvatar: false,
      addedBy: 'user-1',
      createdAt: DateTime(2026, 7, 14),
    );
  }
}

class _FakeDirectoryRepository extends DirectoryRepository {
  _FakeDirectoryRepository(this.users) : super(ApiClient());

  final List<DirectoryUser> users;

  @override
  Future<List<DirectoryUser>> fetchDirectory() async => users;
}

/// Fakes the `file_picker` platform channel so tests can simulate picking
/// (or cancelling) a document without a real native file dialog.
class _FakeFilePicker extends FilePicker {
  _FakeFilePicker(this.result);

  final FilePickerResult? result;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      result;
}

FilePickerResult _pdfPickResult({String name = 'notes.pdf', List<int>? bytes}) {
  final data = Uint8List.fromList(bytes ?? utf8.encode('%PDF-1.4 fake document body'));
  return FilePickerResult([PlatformFile(name: name, size: data.length, bytes: data)]);
}

/// Pushes [NewIdeaScreen] from a stub screen (rather than pumping it as
/// `home`) so the value it pops with is observable.
class _Harness extends StatefulWidget {
  const _Harness({super.key});

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  Map<String, dynamic>? poppedValue;
  bool _hasPopped = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            final result = await Navigator.of(context).push<Map<String, dynamic>?>(
              MaterialPageRoute(builder: (_) => const NewIdeaScreen()),
            );
            setState(() {
              poppedValue = result;
              _hasPopped = true;
            });
          },
          child: const Text('Open'),
        ),
      ),
    );
  }

  // Exposed for assertions once a pop has actually happened.
  bool get hasPopped => _hasPopped;
}

Future<_HarnessState> _pumpAndOpen(
  WidgetTester tester,
  IdeasRepository repo, {
  List<Category>? categories,
  DocumentsRepository? documentsRepo,
  MembersRepository? membersRepo,
  List<DirectoryUser>? directory,
  List<Team>? teams,
  AppUser? currentUser,
  FilePickerResult? pickResult,
}) async {
  FilePicker.platform = _FakeFilePicker(pickResult ?? _pdfPickResult());

  // The form is taller than the default 800x600 test surface — a plain
  // ListView keeps far-off children as real (interactive) elements, but
  // Flutter's viewport still treats them as offstage for hit-testing until
  // scrolled into range, which trips up finders below the fold. Growing the
  // surface instead of sprinkling `ensureVisible`/`skipOffstage` everywhere
  // keeps every field reachable by a plain `find`.
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final key = GlobalKey<_HarnessState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ideasRepositoryProvider.overrideWithValue(repo),
        categoriesProvider.overrideWith((ref) async => categories ?? const <Category>[]),
        documentsRepositoryProvider.overrideWithValue(documentsRepo ?? _FakeDocumentsRepository()),
        membersRepositoryProvider.overrideWithValue(membersRepo ?? _FakeMembersRepository()),
        directoryRepositoryProvider.overrideWithValue(_FakeDirectoryRepository(directory ?? const [])),
        teamsProvider.overrideWith((ref) async => teams ?? const <Team>[]),
        currentUserProvider.overrideWith((ref) async {
          if (currentUser == null) throw Exception('no signed-in user in this test');
          return currentUser;
        }),
      ],
      child: MaterialApp(home: _Harness(key: key)),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return key.currentState!;
}

Future<void> _fillTitleAndDescription(
  WidgetTester tester, {
  String title = 'Add dark mode',
  String description = 'Would love this.',
}) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'Title *'), title);
  await tester.enterText(find.widgetWithText(TextFormField, 'Description *'), description);
}

Future<void> _attachDocument(WidgetTester tester) async {
  await tester.tap(find.text('Click to upload a document'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: '');
  });

  testWidgets('blocks submission and shows a validation error when title is empty', (tester) async {
    final repo = _FakeIdeasRepository();
    final harness = await _pumpAndOpen(tester, repo);

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Title is required.'), findsOneWidget);
    expect(repo.callCount, 0);
    expect(repo.duplicateCheckCallCount, 0);
    expect(harness.hasPopped, isFalse);
  });

  testWidgets('blocks submission and shows a validation error when description is empty', (tester) async {
    final repo = _FakeIdeasRepository();
    final harness = await _pumpAndOpen(tester, repo);

    await tester.enterText(find.widgetWithText(TextFormField, 'Title *'), 'Add dark mode');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Description is required.'), findsOneWidget);
    expect(repo.callCount, 0);
    expect(harness.hasPopped, isFalse);
  });

  testWidgets('blocks submission and shows an error when no document is attached', (tester) async {
    final repo = _FakeIdeasRepository();
    final harness = await _pumpAndOpen(tester, repo);

    await _fillTitleAndDescription(tester);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Please attach a document.'), findsOneWidget);
    expect(repo.callCount, 0);
    expect(harness.hasPopped, isFalse);
  });

  testWidgets('submits the form, sends the picked team, and pops created:true on success', (tester) async {
    final repo = _FakeIdeasRepository();
    final documentsRepo = _FakeDocumentsRepository();
    final category = Category(id: 'cat-1', name: 'UX', createdAt: DateTime(2026, 1, 1));
    final teams = [
      Team(id: 'team-1', name: 'Design', createdAt: DateTime(2026, 1, 1)),
      Team(id: 'team-2', name: 'Growth', createdAt: DateTime(2026, 1, 1)),
    ];
    final harness = await _pumpAndOpen(
      tester,
      repo,
      categories: [category],
      documentsRepo: documentsRepo,
      teams: teams,
      currentUser: _sampleUser(teamIds: const ['team-1', 'team-2']),
    );

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);

    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UX').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('My team only'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Growth').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(repo.duplicateCheckCallCount, 1);
    expect(repo.callCount, 1);
    expect(repo.lastTitle, 'Add dark mode');
    expect(repo.lastDescription, 'Would love this.');
    expect(repo.lastCategoryId, 'cat-1');
    expect(repo.lastVisibility, IdeaVisibility.team);
    expect(repo.lastTeamId, 'team-2');
    expect(repo.lastIsAnonymous, isFalse);
    expect(documentsRepo.callCount, 1);
    expect(documentsRepo.lastIdeaId, 'idea-new');
    expect(documentsRepo.lastFilename, 'notes.pdf');
    expect(documentsRepo.lastMimeType, 'application/pdf');
    expect(harness.hasPopped, isTrue);
    expect(harness.poppedValue?['created'], isTrue);
    expect(harness.poppedValue?['warning'], isNull);
    expect(find.byType(NewIdeaScreen), findsNothing);
  });

  testWidgets('disables the team-only option until the caller belongs to a team', (tester) async {
    final repo = _FakeIdeasRepository();
    await _pumpAndOpen(tester, repo, currentUser: _sampleUser());

    expect(find.text('My team only (join a team first)'), findsOneWidget);
    await tester.tap(find.text('My team only (join a team first)'));
    await tester.pumpAndSettle();

    // Still disabled — no team dropdown appears, visibility stays company.
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
  });

  testWidgets('stages a picked collaborator and adds them once the idea is created', (tester) async {
    final repo = _FakeIdeasRepository();
    final membersRepo = _FakeMembersRepository();
    final directory = [
      DirectoryUser(id: 'user-2', name: 'Sam Lead', username: 'sam', hasAvatar: false),
    ];
    final harness = await _pumpAndOpen(
      tester,
      repo,
      membersRepo: membersRepo,
      directory: directory,
      currentUser: _sampleUser(),
    );

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);

    await tester.enterText(find.widgetWithText(TextField, 'Add a member'), 'Sam');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sam Lead'));
    await tester.pumpAndSettle();

    expect(find.text('Sam Lead'), findsOneWidget); // now shown as a selected member row

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(membersRepo.addedUserIds, ['user-2']);
    expect(membersRepo.lastIdeaId, 'idea-new');
    expect(harness.poppedValue?['created'], isTrue);
  });

  testWidgets('a failed document upload does not block navigation, but surfaces a warning', (tester) async {
    final repo = _FakeIdeasRepository();
    final documentsRepo = _FakeDocumentsRepository(error: Exception('upload failed'));
    final harness = await _pumpAndOpen(tester, repo, documentsRepo: documentsRepo);

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(repo.callCount, 1);
    expect(harness.poppedValue?['created'], isTrue);
    expect(harness.poppedValue?['warning'], contains("document couldn't be attached"));
  });

  testWidgets('a failed member add does not block navigation, but surfaces a warning', (tester) async {
    final repo = _FakeIdeasRepository();
    final membersRepo = _FakeMembersRepository(error: Exception('add failed'));
    final directory = [
      DirectoryUser(id: 'user-2', name: 'Sam Lead', username: 'sam', hasAvatar: false),
    ];
    final harness = await _pumpAndOpen(
      tester,
      repo,
      membersRepo: membersRepo,
      directory: directory,
      currentUser: _sampleUser(),
    );

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Add a member'), 'Sam');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sam Lead'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(repo.callCount, 1);
    expect(membersRepo.addedUserIds, ['user-2']);
    expect(harness.poppedValue?['created'], isTrue);
    expect(harness.poppedValue?['warning'], contains("member couldn't be added"));
  });

  testWidgets('sends isAnonymous true when the toggle is enabled', (tester) async {
    final repo = _FakeIdeasRepository();
    await _pumpAndOpen(tester, repo);

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Submit anonymously'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(repo.lastIsAnonymous, isTrue);
  });

  testWidgets('surfaces the server validation message inline and stays open', (tester) async {
    final repo = _FakeIdeasRepository(
      error: DioException(
        requestOptions: RequestOptions(path: '/api/ideas'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/ideas'),
          statusCode: 400,
          data: {'error': 'Idea title must be 200 characters or fewer.'},
        ),
        type: DioExceptionType.badResponse,
      ),
    );
    final harness = await _pumpAndOpen(tester, repo);

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Idea title must be 200 characters or fewer.'), findsOneWidget);
    expect(harness.hasPopped, isFalse);
    expect(find.byType(NewIdeaScreen), findsOneWidget);
  });

  testWidgets('shows similar ideas instead of submitting when duplicates are found', (tester) async {
    final match = _sampleIdea(id: 'idea-existing', title: 'Add dark mode support', voteCount: 4);
    final repo = _FakeIdeasRepository(
      duplicates: [DuplicateCandidate(idea: match, similarity: 0.8)],
    );
    final harness = await _pumpAndOpen(tester, repo);

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Similar ideas already exist'), findsOneWidget);
    expect(find.text('Add dark mode support'), findsOneWidget);
    expect(find.text('▲ Upvote (4)'), findsOneWidget);
    expect(repo.callCount, 0);
    expect(harness.hasPopped, isFalse);
  });

  testWidgets('upvoting an existing match pops created:true without creating a new idea', (tester) async {
    final match = _sampleIdea(id: 'idea-existing', title: 'Add dark mode support', voteCount: 4);
    final repo = _FakeIdeasRepository(
      duplicates: [DuplicateCandidate(idea: match, similarity: 0.8)],
    );
    final harness = await _pumpAndOpen(tester, repo);

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('▲ Upvote (4)'));
    await tester.pumpAndSettle();

    expect(repo.voteCallCount, 1);
    expect(repo.lastVotedId, 'idea-existing');
    expect(repo.callCount, 0);
    expect(harness.hasPopped, isTrue);
    expect(harness.poppedValue?['created'], isTrue);
  });

  testWidgets('posting anyway after seeing duplicates still creates the idea', (tester) async {
    final match = _sampleIdea(id: 'idea-existing', title: 'Add dark mode support', voteCount: 4);
    final repo = _FakeIdeasRepository(
      duplicates: [DuplicateCandidate(idea: match, similarity: 0.8)],
    );
    final documentsRepo = _FakeDocumentsRepository();
    final harness = await _pumpAndOpen(tester, repo, documentsRepo: documentsRepo);

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Post it anyway'));
    await tester.pumpAndSettle();

    expect(repo.callCount, 1);
    expect(repo.lastTitle, 'Add dark mode');
    expect(documentsRepo.callCount, 1); // still attaches the previously-picked document
    expect(harness.hasPopped, isTrue);
    expect(harness.poppedValue?['created'], isTrue);
  });

  testWidgets('cancelling the duplicates view closes the screen without submitting', (tester) async {
    final match = _sampleIdea(id: 'idea-existing', title: 'Add dark mode support', voteCount: 4);
    final repo = _FakeIdeasRepository(
      duplicates: [DuplicateCandidate(idea: match, similarity: 0.8)],
    );
    final harness = await _pumpAndOpen(tester, repo);

    await _fillTitleAndDescription(tester);
    await _attachDocument(tester);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(repo.callCount, 0);
    expect(repo.voteCallCount, 0);
    expect(harness.hasPopped, isTrue);
    expect(harness.poppedValue, isNull);
  });
}
