// Mirrors the frozen `Idea` contract in
// Feedback_Board/packages/shared/types.ts — keep both in sync by hand,
// this is a separate client, not a generated type. `text` (the deprecated
// legacy field) is intentionally omitted — nothing client-side reads it.

import 'user.dart';

enum IdeaStatus { submitted, underReview, planned, inProgress, done, declined }

enum IdeaVisibility { team, company }

enum IdeaSort { newest, oldest, votes, votesWeek, discussed }

IdeaStatus ideaStatusFromJson(String value) => switch (value) {
      'under_review' => IdeaStatus.underReview,
      'planned' => IdeaStatus.planned,
      'in_progress' => IdeaStatus.inProgress,
      'done' => IdeaStatus.done,
      'declined' => IdeaStatus.declined,
      _ => IdeaStatus.submitted,
    };

String ideaStatusToJson(IdeaStatus status) => switch (status) {
      IdeaStatus.submitted => 'submitted',
      IdeaStatus.underReview => 'under_review',
      IdeaStatus.planned => 'planned',
      IdeaStatus.inProgress => 'in_progress',
      IdeaStatus.done => 'done',
      IdeaStatus.declined => 'declined',
    };

String ideaStatusLabel(IdeaStatus status) => switch (status) {
      IdeaStatus.submitted => 'Submitted',
      IdeaStatus.underReview => 'Under Review',
      IdeaStatus.planned => 'Planned',
      IdeaStatus.inProgress => 'In Progress',
      IdeaStatus.done => 'Done',
      IdeaStatus.declined => 'Declined',
    };

IdeaVisibility ideaVisibilityFromJson(String value) =>
    value == 'team' ? IdeaVisibility.team : IdeaVisibility.company;

String ideaVisibilityToJson(IdeaVisibility visibility) =>
    visibility == IdeaVisibility.team ? 'team' : 'company';

String ideaSortToJson(IdeaSort sort) => switch (sort) {
      IdeaSort.newest => 'newest',
      IdeaSort.oldest => 'oldest',
      IdeaSort.votes => 'votes',
      IdeaSort.votesWeek => 'votes_week',
      IdeaSort.discussed => 'discussed',
    };

/// Matches web's `SORT_OPTIONS`/`DATE_ORDER_OPTIONS` labels in Board.tsx.
String ideaSortLabel(IdeaSort sort) => switch (sort) {
      IdeaSort.votes => 'Most voted',
      IdeaSort.votesWeek => 'Most voted this week',
      IdeaSort.discussed => 'Most discussed',
      IdeaSort.newest => 'Newest to oldest',
      IdeaSort.oldest => 'Oldest to newest',
    };

/// Mirrors server's `canManageIdea`
/// (Feedback_Board/server/src/repositories/ideas.repository.ts): any
/// `company_admin`, or the `team_lead` of the idea's own team. Uses the
/// full `teamIds` list, not the single `teamId`, matching the server exactly
/// (web's own `useCanManageIdea` only compares the single field). UI
/// affordance only — the server re-checks independently.
bool canManageIdea(AppUser user, Idea idea) {
  if (user.role == Role.companyAdmin) return true;
  return user.role == Role.teamLead && idea.teamId != null && user.teamIds.contains(idea.teamId);
}

class Idea {
  final String id;
  final String title;
  final String description;
  final IdeaStatus status;
  final String submitterId;
  final String submitterName;
  final String submitterUsername;
  final bool submitterHasAvatar;
  final int voteCount;
  final bool hasVoted;
  final bool isOwn;
  final DateTime createdAt;
  final String? teamId;
  final IdeaVisibility visibility;
  final bool isAnonymous;
  final String? categoryId;
  final int commentCount;
  final String? mergedIntoId;
  final DateTime? archivedAt;
  final bool isCollaborator;

  Idea({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.submitterId,
    required this.submitterName,
    required this.submitterUsername,
    required this.submitterHasAvatar,
    required this.voteCount,
    required this.hasVoted,
    required this.isOwn,
    required this.createdAt,
    required this.teamId,
    required this.visibility,
    required this.isAnonymous,
    required this.categoryId,
    required this.commentCount,
    required this.mergedIntoId,
    required this.archivedAt,
    required this.isCollaborator,
  });

  factory Idea.fromJson(Map<String, dynamic> json) => Idea(
        id: json['id'] as String,
        title: json['title'] as String,
        description: json['description'] as String? ?? '',
        status: ideaStatusFromJson(json['status'] as String),
        submitterId: json['submitterId'] as String,
        submitterName: json['submitterName'] as String,
        submitterUsername: json['submitterUsername'] as String,
        submitterHasAvatar: json['submitterHasAvatar'] as bool,
        voteCount: json['voteCount'] as int,
        hasVoted: json['hasVoted'] as bool,
        isOwn: json['isOwn'] as bool,
        createdAt: DateTime.parse(json['createdAt'] as String),
        teamId: json['teamId'] as String?,
        visibility: ideaVisibilityFromJson(json['visibility'] as String),
        isAnonymous: json['isAnonymous'] as bool,
        categoryId: json['categoryId'] as String?,
        commentCount: json['commentCount'] as int,
        mergedIntoId: json['mergedIntoId'] as String?,
        archivedAt: json['archivedAt'] != null
            ? DateTime.parse(json['archivedAt'] as String)
            : null,
        isCollaborator: json['isCollaborator'] as bool,
      );

  /// Used for the optimistic vote/comment-count updates in [VoteButton] and
  /// the idea detail screen's comment section — server responses replace
  /// the whole [Idea] anyway, this only covers the client-side guess in
  /// between the tap and the response landing.
  Idea copyWith({int? voteCount, bool? hasVoted, int? commentCount}) => Idea(
        id: id,
        title: title,
        description: description,
        status: status,
        submitterId: submitterId,
        submitterName: submitterName,
        submitterUsername: submitterUsername,
        submitterHasAvatar: submitterHasAvatar,
        voteCount: voteCount ?? this.voteCount,
        hasVoted: hasVoted ?? this.hasVoted,
        isOwn: isOwn,
        createdAt: createdAt,
        teamId: teamId,
        visibility: visibility,
        isAnonymous: isAnonymous,
        categoryId: categoryId,
        commentCount: commentCount ?? this.commentCount,
        mergedIntoId: mergedIntoId,
        archivedAt: archivedAt,
        isCollaborator: isCollaborator,
      );
}
