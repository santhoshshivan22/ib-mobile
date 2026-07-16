import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/ideas_repository.dart';
import '../../core/me_repository.dart';
import '../../core/widgets/report_idea_dialog.dart';
import '../../models/category.dart';
import '../../models/idea.dart';
import '../../models/user.dart';
import '../board/widgets/idea_card.dart';
import '../board/widgets/vote_button.dart';
import 'widgets/comment_section.dart';
import 'widgets/documents_section.dart';
import 'widgets/members_section.dart';
import 'widgets/resource_links_section.dart';

/// Idea detail screen (PRD §11 Phase 1, Step 1.2/1.4): field-for-field
/// parity with web's `IdeaDetailModal`. Status changes are deliberately
/// web-only on mobile (no status-change control here, unlike an earlier
/// version of this screen) — no single-idea GET exists in api-contract.md —
/// see [IdeasRepository.fetchIdeaById] for why this reuses the same
/// `GET /api/ideas` list the Board tab already calls, and how that
/// collapses "doesn't exist" and "not visible to me" into one clean state.
class IdeaDetailScreen extends ConsumerStatefulWidget {
  const IdeaDetailScreen({super.key, required this.ideaId});

  final String ideaId;

  @override
  ConsumerState<IdeaDetailScreen> createState() => _IdeaDetailScreenState();
}

class _IdeaDetailScreenState extends ConsumerState<IdeaDetailScreen> {
  Idea? _idea;
  String? _error;
  bool _isLoading = true;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _notFound = false;
    });
    try {
      final idea = await ref.read(ideasRepositoryProvider).fetchIdeaById(widget.ideaId);
      if (!mounted) return;
      setState(() {
        _idea = idea;
        _notFound = idea == null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final categoriesById = categoriesAsync.maybeWhen(
      data: (categories) => {for (final c in categories) c.id: c},
      orElse: () => const <String, Category>{},
    );
    // valueOrNull, not value — an errored/loading currentUserProvider (e.g.
    // a transient /api/me hiccup) should just hide the Members/Documents
    // manage affordances, not crash the whole read-only detail view beneath.
    final currentUser = ref.watch(currentUserProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(_idea?.title ?? 'Idea'),
        actions: [
          if (_idea != null && !_idea!.isOwn)
            IconButton(
              icon: const Icon(Icons.flag_outlined),
              tooltip: 'Report this idea',
              onPressed: _handleReport,
            ),
        ],
      ),
      body: SafeArea(child: _buildBody(categoriesById, currentUser)),
    );
  }

  Future<void> _handleReport() async {
    final idea = _idea;
    if (idea == null) return;
    final reported = await showReportIdeaDialog(context, idea.id);
    if (reported == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reported to moderators.')),
      );
    }
  }

  Widget _buildBody(Map<String, Category> categoriesById, AppUser? currentUser) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_notFound) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.visibility_off_outlined, size: 40),
              SizedBox(height: 12),
              Text("This idea isn't available.", textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    final idea = _idea!;
    final category = idea.categoryId != null ? categoriesById[idea.categoryId] : null;
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              StatusBadge(status: idea.status),
              if (category != null) OutlineChip(label: category.name),
              OutlineChip(
                label: idea.visibility == IdeaVisibility.team ? 'Team-only' : 'Company-wide',
              ),
              if (idea.isAnonymous) const OutlineChip(label: 'Anonymous'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  'by ${idea.submitterName} · '
                  '${_formatDateTime(idea.createdAt)} · '
                  '${idea.voteCount} vote${idea.voteCount == 1 ? '' : 's'} · '
                  '${idea.commentCount} comment${idea.commentCount == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              VoteButton(idea: idea, onChanged: _handleIdeaChanged),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            idea.description.isNotEmpty ? idea.description : 'No short description provided.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          MembersSection(
            ideaId: idea.id,
            submitterId: idea.submitterId,
            canManage: _canManageCollab(idea, currentUser),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          DocumentsSection(
            ideaId: idea.id,
            canAdd: _canManageCollab(idea, currentUser),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          ResourceLinksSection(
            ideaId: idea.id,
            canAdd: _canManageCollab(idea, currentUser),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          CommentSection(
            ideaId: idea.id,
            canModerate: currentUser != null && canManageIdea(currentUser, idea),
            onCommentCountChanged: (delta) =>
                setState(() => _idea = idea.copyWith(commentCount: idea.commentCount + delta)),
          ),
        ],
      ),
    );
  }

  void _handleIdeaChanged(Idea updated) => setState(() => _idea = updated);

  /// The Members/Documents/Resources management rule per api-contract.md —
  /// submitter or `company_admin` only. Deliberately narrower than
  /// [canManageIdea] (which also allows the idea's `team_lead`, used
  /// instead for the comment-moderation gate above).
  bool _canManageCollab(Idea idea, AppUser? currentUser) =>
      currentUser != null && (idea.isOwn || currentUser.role == Role.companyAdmin);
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
