import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/report_idea_dialog.dart';
import '../../../core/widgets/user_avatar_view.dart';
import '../../../models/category.dart';
import '../../../models/idea.dart';
import 'vote_button.dart';

/// Card rendering for one [Idea] — shared by the Board and (Step 1.8)
/// My Ideas tabs. Mirrors `web/src/components/IdeaCard.tsx`'s summary
/// fields; status-change actions arrive in a later step.
class IdeaCard extends ConsumerWidget {
  const IdeaCard({
    super.key,
    required this.idea,
    required this.category,
    required this.onTap,
    required this.onVoted,
  });

  final Idea idea;
  final Category? category;
  final VoidCallback onTap;

  /// Called with the updated [Idea] after every optimistic bump, server
  /// response, and rollback — see [VoteButton] — so the parent list can keep
  /// this card's row in sync with the rest of the Board.
  final ValueChanged<Idea> onVoted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isTerminalDone = idea.status == IdeaStatus.done || idea.status == IdeaStatus.declined;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Opacity(
          opacity: isTerminalDone ? 0.75 : 1,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!idea.isAnonymous) ...[
                      UserAvatarView(
                        userId: idea.submitterId,
                        name: idea.submitterName,
                        hasAvatar: idea.submitterHasAvatar,
                        radius: 16,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        idea.title,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(status: idea.status),
                  ],
                ),
                if (idea.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    idea.description,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (category != null) OutlineChip(label: category!.name),
                    OutlineChip(
                      label: idea.visibility == IdeaVisibility.team ? 'Team-only' : 'Company-wide',
                    ),
                    if (idea.isAnonymous) const OutlineChip(label: 'Anonymous'),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'by ${idea.submitterName} · ${_formatDate(idea.createdAt)}',
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    VoteButton(idea: idea, onChanged: onVoted),
                    const SizedBox(width: 8),
                    Icon(Icons.mode_comment_outlined, size: 16, color: theme.disabledColor),
                    const SizedBox(width: 4),
                    Text('${idea.commentCount}', style: theme.textTheme.bodySmall),
                    if (!idea.isOwn) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        icon: const Icon(Icons.flag_outlined, size: 16),
                        tooltip: 'Report this idea',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _handleReport(context),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleReport(BuildContext context) async {
    final reported = await showReportIdeaDialog(context, idea.id);
    if (reported == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reported to moderators.')),
      );
    }
  }
}

String _formatDate(DateTime date) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

/// Public so [IdeaDetailScreen] can reuse the same badge styling for
/// field-for-field parity with web's `IdeaDetailModal`.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final IdeaStatus status;

  static const Map<IdeaStatus, Color> _colors = {
    IdeaStatus.submitted: Colors.blueGrey,
    IdeaStatus.underReview: Colors.blue,
    IdeaStatus.planned: Colors.purple,
    IdeaStatus.inProgress: Colors.orange,
    IdeaStatus.done: Colors.green,
    IdeaStatus.declined: Colors.red,
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[status] ?? Colors.blueGrey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        ideaStatusLabel(status),
        style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

/// Public so [IdeaDetailScreen] can reuse the same badge styling for
/// field-for-field parity with web's `IdeaDetailModal`.
class OutlineChip extends StatelessWidget {
  const OutlineChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: theme.textTheme.bodySmall),
    );
  }
}
