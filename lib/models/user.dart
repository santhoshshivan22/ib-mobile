// Mirrors the frozen `User` contract in
// Feedback_Board/packages/shared/types.ts — keep both in sync by hand,
// this is a separate client, not a generated type.

enum Role { member, teamLead, companyAdmin }

enum NotificationPreference { immediate, digest, off }

enum ApprovalStatus { pending, approved, rejected }

Role roleFromJson(String value) => switch (value) {
      'team_lead' => Role.teamLead,
      'company_admin' => Role.companyAdmin,
      _ => Role.member,
    };

String roleToJson(Role role) => switch (role) {
      Role.member => 'member',
      Role.teamLead => 'team_lead',
      Role.companyAdmin => 'company_admin',
    };

String roleLabel(Role role) => switch (role) {
      Role.member => 'Member',
      Role.teamLead => 'Team Lead',
      Role.companyAdmin => 'Company Admin',
    };

NotificationPreference notificationPreferenceFromJson(String value) =>
    switch (value) {
      'digest' => NotificationPreference.digest,
      'off' => NotificationPreference.off,
      _ => NotificationPreference.immediate,
    };

String notificationPreferenceToJson(NotificationPreference preference) => switch (preference) {
      NotificationPreference.immediate => 'immediate',
      NotificationPreference.digest => 'digest',
      NotificationPreference.off => 'off',
    };

String notificationPreferenceLabel(NotificationPreference preference) => switch (preference) {
      NotificationPreference.immediate => 'Immediate',
      NotificationPreference.digest => 'Weekly digest',
      NotificationPreference.off => 'Off',
    };

ApprovalStatus approvalStatusFromJson(String value) => switch (value) {
      'approved' => ApprovalStatus.approved,
      'rejected' => ApprovalStatus.rejected,
      _ => ApprovalStatus.pending,
    };

class AppUser {
  final String id;
  final String clerkId;
  final String username;
  final String email;
  final String name;
  final Role role;
  final String? teamId;
  final List<String> teamIds;
  final NotificationPreference notificationPreference;
  final bool isRestricted;
  final ApprovalStatus approvalStatus;
  final bool hasAvatar;

  AppUser({
    required this.id,
    required this.clerkId,
    required this.username,
    required this.email,
    required this.name,
    required this.role,
    required this.teamId,
    required this.teamIds,
    required this.notificationPreference,
    required this.isRestricted,
    required this.approvalStatus,
    required this.hasAvatar,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        clerkId: json['clerkId'] as String,
        username: json['username'] as String,
        email: json['email'] as String,
        name: json['name'] as String,
        role: roleFromJson(json['role'] as String),
        teamId: json['teamId'] as String?,
        teamIds: (json['teamIds'] as List<dynamic>).cast<String>(),
        notificationPreference:
            notificationPreferenceFromJson(json['notificationPreference'] as String),
        isRestricted: json['isRestricted'] as bool,
        approvalStatus: approvalStatusFromJson(json['approvalStatus'] as String),
        hasAvatar: json['hasAvatar'] as bool,
      );
}
