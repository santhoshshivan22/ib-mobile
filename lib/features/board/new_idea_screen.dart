import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/documents_repository.dart';
import '../../core/ideas_repository.dart';
import '../../core/me_repository.dart';
import '../../core/members_repository.dart';
import '../../core/teams_repository.dart';
import '../../core/widgets/member_picker.dart';
import '../../core/widgets/user_avatar_view.dart';
import '../../models/directory_user.dart';
import '../../models/duplicate_candidate.dart';
import '../../models/idea.dart';
import '../../models/team.dart';

const _maxTitleLength = 200;
const _maxDocumentBytes = 8 * 1024 * 1024;

const _documentMimeTypesByExtension = {
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'txt': 'text/plain',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
};

/// A locally-picked file waiting for an idea id to attach to —
/// `POST /api/ideas/:id/documents` needs one to exist first, so this just
/// holds the bytes until `_submitIdea` has created the idea.
class _PendingDocument {
  const _PendingDocument(
      {required this.filename, required this.mimeType, required this.bytes});

  final String filename;
  final String mimeType;
  final Uint8List bytes;

  int get sizeBytes => bytes.length;
}

/// "New Idea" form (PRD §11 Phase 1 Step 1.3, extended in Phase 2 Steps
/// 2.1/2.2, and reusing the Phase 3 Step 3.1/3.2 members/documents
/// repositories): field-for-field parity with
/// `web/src/components/AddIdeaModal.tsx` — Title, Description, and Document
/// are all required client-side exactly like the website (the API contract
/// itself only requires `title`; the rest is a client-side UX rule mirrored
/// from web, not something the server enforces). Before the real submission,
/// checks `POST /api/ideas/check-duplicates` with the title — a hit swaps
/// the form out for a "similar ideas" view (upvote one of them, or post
/// anyway). `isAnonymous` masking itself is entirely server-side (see
/// `maskAnonymousIdea` in `Feedback_Board/server/src/repositories/ideas.repository.ts`)
/// — this screen only needs to send the flag, never decide who sees what.
/// Once the idea exists, the picked document and any staged collaborators
/// are attached via their own endpoints (`documentsRepositoryProvider`,
/// `membersRepositoryProvider`) — failures there are non-fatal (the idea is
/// already posted) and surface as a warning string in the pop result instead
/// of blocking the flow.
///
/// Pops a `{'created': bool, 'warning'?: String}` map: `created` tells
/// [BoardScreen] whether to refresh its list (true for both a successful
/// post and an "upvote instead"); `warning`, when present, is shown as a
/// SnackBar there. Pops `null` on cancel.
class NewIdeaScreen extends ConsumerStatefulWidget {
  const NewIdeaScreen({super.key});

  @override
  ConsumerState<NewIdeaScreen> createState() => _NewIdeaScreenState();
}

class _NewIdeaScreenState extends ConsumerState<NewIdeaScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  String? _categoryId;
  IdeaVisibility _visibility = IdeaVisibility.company;
  String? _teamId;
  bool _isAnonymous = false;
  bool _isSubmitting = false;
  String? _submitError;

  _PendingDocument? _document;
  String? _documentError;

  List<DirectoryUser>? _directory;
  final List<DirectoryUser> _selectedMembers = [];

  /// Non-null once `check-duplicates` returns at least one match — swaps
  /// the form out for the "similar ideas" view until the user cancels,
  /// upvotes one, or posts anyway.
  List<DuplicateCandidate>? _duplicates;

  @override
  void initState() {
    super.initState();
    ref.read(directoryRepositoryProvider).fetchDirectory().then((directory) {
      if (mounted) setState(() => _directory = directory);
    }).catchError((Object _) {
      // Add-members is optional — a failed directory load just means that
      // section stays hidden, not a blocking error for the rest of the form.
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  /// Client-side "is something there" checks only — length limits, team
  /// membership rules, and category existence are the server's call
  /// (api-contract.md's `POST /api/ideas` 400s), surfaced below on failure.
  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_document == null) {
      setState(() => _documentError = 'Please attach a document.');
      return;
    }
    if (_visibility == IdeaVisibility.team &&
        (_teamId == null || _teamId!.isEmpty)) {
      setState(() => _submitError = 'Select a team to post into.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      final matches = await ref
          .read(ideasRepositoryProvider)
          .checkDuplicates(_titleController.text.trim());
      if (matches.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _duplicates = matches;
          _isSubmitting = false;
        });
        return;
      }
      await _submitIdea();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitError = apiErrorMessage(e);
        _isSubmitting = false;
      });
    }
  }

  Future<void> _submitIdea() async {
    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      final idea = await ref.read(ideasRepositoryProvider).createIdea(
            title: _titleController.text.trim(),
            description: _descriptionController.text.trim(),
            visibility: _visibility,
            categoryId: _categoryId,
            isAnonymous: _isAnonymous,
            teamId: _visibility == IdeaVisibility.team ? _teamId : null,
          );

      final warnings = <String>[];
      final document = _document;
      if (document != null) {
        try {
          await ref.read(documentsRepositoryProvider).uploadDocument(
                idea.id,
                filename: document.filename,
                mimeType: document.mimeType,
                dataBase64: base64Encode(document.bytes),
              );
        } catch (e) {
          warnings.add(
              "Idea posted, but the document couldn't be attached: ${apiErrorMessage(e)}");
        }
      }
      for (final member in _selectedMembers) {
        try {
          await ref
              .read(membersRepositoryProvider)
              .addMember(idea.id, member.id);
        } catch (e) {
          warnings.add(
              "Idea posted, but a member couldn't be added: ${apiErrorMessage(e)}");
        }
      }

      if (!mounted) return;
      Navigator.of(context).pop({
        'created': true,
        if (warnings.isNotEmpty) 'warning': warnings.join('\n'),
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitError = apiErrorMessage(e);
        _isSubmitting = false;
      });
    }
  }

  Future<void> _voteExisting(Idea idea) async {
    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      await ref.read(ideasRepositoryProvider).voteIdea(idea.id);
      if (!mounted) return;
      Navigator.of(context).pop({'created': true});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitError = apiErrorMessage(e);
        _isSubmitting = false;
      });
    }
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: _documentMimeTypesByExtension.keys.toList(),
      withData: true,
    );
    final picked = result?.files.single;
    final bytes = picked?.bytes;
    if (picked == null || bytes == null) return;

    if (bytes.isEmpty || bytes.length > _maxDocumentBytes) {
      setState(() => _documentError = 'File must be between 1 byte and 8MB.');
      return;
    }
    final extension = picked.extension?.toLowerCase();
    final mimeType =
        extension != null ? _documentMimeTypesByExtension[extension] : null;
    if (mimeType == null) {
      setState(() {
        _documentError =
            'Unsupported file type. Allowed: PDF, Word, plain text, PNG, JPEG.';
      });
      return;
    }

    setState(() {
      _document = _PendingDocument(
          filename: picked.name, mimeType: mimeType, bytes: bytes);
      _documentError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return _duplicates == null
        ? _buildForm(context)
        : _buildDuplicatesView(context);
  }

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);
    final categoriesAsync = ref.watch(categoriesProvider);
    final teamsAsync = ref.watch(teamsProvider);
    final currentUser = ref.watch(currentUserProvider).valueOrNull;
    final myTeams = (teamsAsync.valueOrNull ?? const <Team>[])
        .where((t) => currentUser?.teamIds.contains(t.id) ?? false)
        .toList();
    final hasTeam = myTeams.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Idea'),
        actions: [
          TextButton(
            onPressed: _isSubmitting ? null : _handleSubmit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Submit'),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_submitError != null) ...[
                _ErrorBanner(message: _submitError!),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _titleController,
                maxLength: _maxTitleLength,
                decoration: const InputDecoration(
                  labelText: 'Title *',
                  border: OutlineInputBorder(),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                textInputAction: TextInputAction.next,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Title is required.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description *',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                minLines: 3,
                maxLines: 6,
                textInputAction: TextInputAction.newline,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Description is required.'
                    : null,
              ),
              const SizedBox(height: 16),
              _buildDocumentField(theme),
              const SizedBox(height: 24),
              categoriesAsync.when(
                data: (categories) => DropdownButtonFormField<String?>(
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Category (optional)',
                    border: OutlineInputBorder(),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  ),
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('No category')),
                    ...categories.map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => _categoryId = value),
                ),
                loading: () => const LinearProgressIndicator(),
                error: (_, __) => const Text(
                  'Could not load categories — you can still submit without one.',
                ),
              ),
              const SizedBox(height: 16),
              _buildVisibilityField(theme, myTeams, hasTeam),
              const SizedBox(height: 16),
              _buildMembersField(theme, currentUser?.id),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Submit anonymously'),
                subtitle: const Text(
                  'Your identity is hidden from everyone except company admins, '
                  'who must explicitly reveal it.',
                ),
                value: _isAnonymous,
                onChanged: (value) => setState(() => _isAnonymous = value),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDocumentField(ThemeData theme) {
    final document = _document;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Document *', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (document != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.insert_drive_file_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        document.filename,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(_formatBytes(document.sizeBytes),
                          style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                TextButton(
                    onPressed: _pickDocument, child: const Text('Change')),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Remove selected document',
                  onPressed: () => setState(() => _document = null),
                ),
              ],
            ),
          )
        else
          OutlinedButton.icon(
            onPressed: _pickDocument,
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('Click to upload a document'),
          ),
        const SizedBox(height: 4),
        Text('PDF, Word, TXT, PNG or JPEG · up to 8MB',
            style: theme.textTheme.bodySmall),
        if (_documentError != null) ...[
          const SizedBox(height: 4),
          Text(_documentError!,
              style: TextStyle(color: theme.colorScheme.error)),
        ],
      ],
    );
  }

  Widget _buildVisibilityField(
      ThemeData theme, List<Team> myTeams, bool hasTeam) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Visibility', style: theme.textTheme.bodySmall),
        RadioListTile<IdeaVisibility>(
          contentPadding: EdgeInsets.zero,
          title: const Text('Company-wide'),
          value: IdeaVisibility.company,
          groupValue: _visibility,
          onChanged: (value) => setState(() => _visibility = value!),
        ),
        RadioListTile<IdeaVisibility>(
          contentPadding: EdgeInsets.zero,
          title: Text(
              hasTeam ? 'My team only' : 'My team only (join a team first)'),
          value: IdeaVisibility.team,
          groupValue: _visibility,
          onChanged: !hasTeam
              ? null
              : (value) => setState(() {
                    _visibility = value!;
                    _teamId ??= myTeams.first.id;
                  }),
        ),
        if (_visibility == IdeaVisibility.team && hasTeam) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _teamId ?? myTeams.first.id,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Team',
              border: OutlineInputBorder(),
              floatingLabelBehavior: FloatingLabelBehavior.always,
            ),
            items: myTeams
                .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                .toList(),
            onChanged: (value) => setState(() => _teamId = value),
          ),
        ],
      ],
    );
  }

  Widget _buildMembersField(ThemeData theme, String? currentUserId) {
    final directory = _directory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Add members (optional)', style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          'Building this idea together with someone? Add them so you can work on it as a team.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final member in _selectedMembers)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: UserAvatarView(
                userId: member.id,
                name: member.name,
                hasAvatar: member.hasAvatar,
                radius: 14,
              ),
              title: Text(member.name),
              subtitle: Text('@${member.username}'),
              trailing: IconButton(
                icon: const Icon(Icons.close, size: 18),
                tooltip: 'Remove',
                onPressed: () =>
                    setState(() => _selectedMembers.remove(member)),
              ),
            ),
          ),
        if (directory != null)
          MemberPicker(
            directory: directory,
            excludeUserIds: {
              if (currentUserId != null) currentUserId,
              ..._selectedMembers.map((m) => m.id),
            },
            onAdd: (user) => setState(() => _selectedMembers.add(user)),
          ),
      ],
    );
  }

  Widget _buildDuplicatesView(BuildContext context) {
    final duplicates = _duplicates!;
    return Scaffold(
      appBar: AppBar(title: const Text('Similar ideas already exist')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "These look similar to what you're about to post — upvote one "
                'instead, or post yours anyway.',
              ),
              const SizedBox(height: 16),
              if (_submitError != null) ...[
                _ErrorBanner(message: _submitError!),
                const SizedBox(height: 16),
              ],
              Expanded(
                child: ListView.separated(
                  itemCount: duplicates.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, index) {
                    final match = duplicates[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        match.idea.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: OutlinedButton(
                        onPressed: _isSubmitting
                            ? null
                            : () => _voteExisting(match.idea),
                        child: Text('▲ Upvote (${match.idea.voteCount})'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _isSubmitting ? null : _submitIdea,
                    child: Text(_isSubmitting ? 'Posting…' : 'Post it anyway'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
      ),
    );
  }
}
