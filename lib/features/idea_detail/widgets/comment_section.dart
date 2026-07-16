import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/comments_repository.dart';
import '../../../models/comment.dart';

const _maxCommentLength = 2000;

/// Threaded comments section for the idea detail screen — mirrors
/// `web/src/components/CommentThread.tsx`: flat list (replies indented one
/// level, matching the API's single-level `parentCommentId`), a post form,
/// and role-gated soft-delete.
class CommentSection extends ConsumerStatefulWidget {
  const CommentSection({
    super.key,
    required this.ideaId,
    required this.canModerate,
    required this.onCommentCountChanged,
  });

  final String ideaId;

  /// Mirrors web's `canManage` passed as `CommentThread`'s `canModerate` —
  /// same `canManageIdea` rule (`team_lead` of the idea's team, or any
  /// `company_admin`), re-checked independently by the server regardless of
  /// what this hides.
  final bool canModerate;

  /// Called with +1 after a successful post and -1 after a successful
  /// delete, so the detail screen's header count stays accurate without a
  /// full idea re-fetch (the server's `commentCount` excludes deleted rows).
  final ValueChanged<int> onCommentCountChanged;

  @override
  ConsumerState<CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends ConsumerState<CommentSection> {
  List<Comment>? _comments;
  String? _loadError;
  final _draftController = TextEditingController();
  String? _replyToId;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _draftController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final comments = await ref.read(commentsRepositoryProvider).fetchComments(widget.ideaId);
      if (!mounted) return;
      setState(() => _comments = comments);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = apiErrorMessage(e));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    final body = _draftController.text.trim();
    if (body.isEmpty || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      final comment = await ref
          .read(commentsRepositoryProvider)
          .postComment(widget.ideaId, body, parentCommentId: _replyToId);
      if (!mounted) return;
      setState(() {
        _comments = [...?_comments, comment];
        _draftController.clear();
        _replyToId = null;
      });
      widget.onCommentCountChanged(1);
    } catch (e) {
      if (!mounted) return;
      _showError(apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _delete(String commentId) async {
    try {
      final deleted = await ref.read(commentsRepositoryProvider).deleteComment(commentId);
      if (!mounted) return;
      setState(() {
        _comments = _comments?.map((c) => c.id == commentId ? deleted : c).toList();
      });
      widget.onCommentCountChanged(-1);
    } catch (e) {
      if (!mounted) return;
      _showError(apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Comments', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        ..._buildList(theme),
        const SizedBox(height: 12),
        _buildForm(theme),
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
    final comments = _comments;
    if (comments == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (comments.isEmpty) {
      return [Text('No comments yet.', style: theme.textTheme.bodySmall)];
    }
    return comments.map((c) => _buildComment(c, theme)).toList();
  }

  Widget _buildComment(Comment comment, ThemeData theme) {
    final isReply = comment.parentCommentId != null;
    final isDeleted = comment.deletedAt != null;
    final initial = comment.authorName.isNotEmpty ? comment.authorName[0].toUpperCase() : '?';

    return Padding(
      padding: EdgeInsets.only(left: isReply ? 32 : 0, bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 14, child: Text(initial, style: const TextStyle(fontSize: 12))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(comment.authorName, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    Text(_formatDateTime(comment.createdAt), style: theme.textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  comment.body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontStyle: isDeleted ? FontStyle.italic : FontStyle.normal,
                    color: isDeleted ? theme.disabledColor : null,
                  ),
                ),
                if (!isDeleted) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (!isReply)
                        TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
                          onPressed: () => setState(() => _replyToId = comment.id),
                          child: const Text('Reply'),
                        ),
                      if (widget.canModerate) ...[
                        const SizedBox(width: 12),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 32),
                            foregroundColor: theme.colorScheme.error,
                          ),
                          onPressed: () => _delete(comment.id),
                          child: const Text('Delete'),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_replyToId != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Text('Replying to comment', style: theme.textTheme.bodySmall),
                const SizedBox(width: 8),
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 24)),
                  onPressed: () => setState(() => _replyToId = null),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _draftController,
                maxLength: _maxCommentLength,
                enabled: !_isSubmitting,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: _replyToId != null ? 'Write a reply…' : 'Add a comment…',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                minLines: 1,
                maxLines: 4,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _draftController.text.trim().isEmpty || _isSubmitting ? null : _submit,
              child: _isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Post'),
            ),
          ],
        ),
      ],
    );
  }
}

String _formatDateTime(DateTime date) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final hour24 = date.hour;
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = hour24 < 12 ? 'AM' : 'PM';
  return '${months[date.month - 1]} ${date.day}, ${date.year}, $hour12:$minute $period';
}
