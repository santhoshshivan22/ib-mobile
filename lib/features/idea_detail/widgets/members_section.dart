import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/members_repository.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/widgets/user_avatar_view.dart';
import '../../../models/directory_user.dart';
import '../../../models/idea_member.dart';

/// Idea detail's Members section (PRD Phase 3, Step 3.1): lists
/// collaborators from `GET /api/ideas/:id/members` for anyone who can view
/// the idea, and — when [canManage] — a search-and-add picker backed by
/// `GET /api/directory`. Mirrors web's `IdeaMembers.tsx`.
class MembersSection extends ConsumerStatefulWidget {
  const MembersSection({
    super.key,
    required this.ideaId,
    required this.submitterId,
    required this.canManage,
  });

  final String ideaId;
  final String submitterId;

  /// `idea.isOwn || currentUser.role == Role.companyAdmin` — narrower than
  /// `canManageIdea` (which also allows the idea's `team_lead`); the API
  /// contract only grants add/remove to the submitter or a company admin.
  final bool canManage;

  @override
  ConsumerState<MembersSection> createState() => _MembersSectionState();
}

class _MembersSectionState extends ConsumerState<MembersSection> {
  List<IdeaMember>? _members;
  List<DirectoryUser>? _directory;
  String? _loadError;
  String? _actionError;
  String? _addingUserId;
  String? _removingUserId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final members = await ref.read(membersRepositoryProvider).fetchMembers(widget.ideaId);
      if (!mounted) return;
      setState(() => _members = members);
      if (widget.canManage) {
        final directory = await ref.read(directoryRepositoryProvider).fetchDirectory();
        if (!mounted) return;
        setState(() => _directory = directory);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = apiErrorMessage(e));
    }
  }

  Future<void> _add(DirectoryUser user) async {
    setState(() {
      _addingUserId = user.id;
      _actionError = null;
    });
    try {
      final member = await ref.read(membersRepositoryProvider).addMember(widget.ideaId, user.id);
      if (!mounted) return;
      setState(() => _members = [...?_members, member]);
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _addingUserId = null);
    }
  }

  Future<void> _remove(String userId) async {
    setState(() {
      _removingUserId = userId;
      _actionError = null;
    });
    try {
      await ref.read(membersRepositoryProvider).removeMember(widget.ideaId, userId);
      if (!mounted) return;
      setState(() => _members = _members?.where((m) => m.userId != userId).toList());
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _removingUserId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Members', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        ..._buildList(theme),
        if (_actionError != null) ...[
          const SizedBox(height: 8),
          Text(_actionError!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (widget.canManage && _directory != null) ...[
          const SizedBox(height: 12),
          MemberPicker(
            directory: _directory!,
            excludeUserIds: {
              widget.submitterId,
              ...?_members?.map((m) => m.userId),
            },
            isAdding: _addingUserId != null,
            onAdd: _add,
          ),
        ],
      ],
    );
  }

  List<Widget> _buildList(ThemeData theme) {
    if (_loadError != null) {
      return [
        Text(_loadError!, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _load, child: const Text('Retry')),
      ];
    }
    final members = _members;
    if (members == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (members.isEmpty) {
      return [Text('No members yet.', style: theme.textTheme.bodySmall)];
    }
    return members.map((m) => _buildMember(m, theme)).toList();
  }

  Widget _buildMember(IdeaMember member, ThemeData theme) {
    final isRemoving = _removingUserId == member.userId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          UserAvatarView(
            userId: member.userId,
            name: member.name,
            hasAvatar: member.hasAvatar,
            radius: 14,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.name, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text('added ${_formatDate(member.createdAt)}', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (widget.canManage)
            isRemoving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Remove',
                    onPressed: () => _remove(member.userId),
                  ),
        ],
      ),
    );
  }
}

String _formatDate(DateTime date) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}
