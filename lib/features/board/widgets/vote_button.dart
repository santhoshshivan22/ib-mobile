import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/ideas_repository.dart';
import '../../../models/idea.dart';

/// Upvote control shared by the Board card and the idea detail screen —
/// mirrors web's `IdeaCard.handleVote`: only enabled when `!hasVoted &&
/// !isOwn` (same `canVote` guard web uses), bumps the count optimistically
/// on tap, and rolls back to the pre-tap [Idea] if
/// `POST /api/ideas/:id/vote` rejects it (self-vote, duplicate vote,
/// network error) — surfacing the server's own message via [apiErrorMessage]
/// rather than a generic one.
class VoteButton extends ConsumerStatefulWidget {
  const VoteButton({super.key, required this.idea, required this.onChanged});

  final Idea idea;
  final ValueChanged<Idea> onChanged;

  @override
  ConsumerState<VoteButton> createState() => _VoteButtonState();
}

class _VoteButtonState extends ConsumerState<VoteButton> {
  bool _isVoting = false;

  bool get _canVote => !widget.idea.hasVoted && !widget.idea.isOwn;

  Future<void> _handleVote() async {
    if (!_canVote || _isVoting) return;
    final original = widget.idea;
    setState(() => _isVoting = true);
    widget.onChanged(original.copyWith(voteCount: original.voteCount + 1, hasVoted: true));

    try {
      final updated = await ref.read(ideasRepositoryProvider).voteIdea(original.id);
      if (!mounted) return;
      widget.onChanged(updated);
    } catch (e) {
      if (!mounted) return;
      widget.onChanged(original);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _isVoting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final idea = widget.idea;
    final color = idea.hasVoted ? theme.colorScheme.primary : theme.disabledColor;

    return InkWell(
      onTap: _canVote && !_isVoting ? _handleVote : null,
      borderRadius: BorderRadius.circular(8),
      customBorder: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _isVoting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: color),
                  )
                : Icon(Icons.arrow_upward, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              '${idea.voteCount}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: idea.hasVoted ? FontWeight.w600 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
