import 'dart:convert';

import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../core/ideas_repository.dart';
import '../../core/me_repository.dart';
import '../../core/push_notifications_service.dart';
import '../../core/teams_repository.dart';
import '../../core/theme_provider.dart';
import '../../core/widgets/user_avatar_view.dart';
import '../../models/idea.dart';
import '../../models/team.dart';
import '../../models/user.dart';

const _maxAvatarBytes = 2 * 1024 * 1024;
const _allowedAvatarMimeTypes = {'image/png', 'image/jpeg', 'image/webp'};
const _avatarRadius = 40.0;
const _coverHeight = 110.0;

/// Mobile Phase 1, Step 1.9/1.10: name/avatar/notification-preference
/// editing (`PUT/DELETE /api/me/avatar`, `PATCH
/// /api/me/notification-preference`), a dark-mode toggle, and sign-out.
/// Body layout mirrors web's `Profile.tsx` profile card (cover banner,
/// overlapping avatar, role badge, ideas-submitted/votes-received stats,
/// and a read-only Email/Role/Team/Notifications info list) — web puts the
/// notification-preference control in `AppShell`'s global topbar instead of
/// the profile card itself, but mobile has no persistent chrome across
/// tabs, so it stays here as a tap-to-pick bottom sheet (same pattern as
/// the Board tab's category picker) rather than a separate global control.
/// Name has no dedicated endpoint — it's sourced from Clerk and re-synced
/// into Postgres on the next `GET /api/me` (see
/// `_saveName`/server/src/db/syncUser.ts), matching how sign-up already
/// sets it.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _nameController = TextEditingController();
  bool _isEditingName = false;
  bool _isSavingName = false;
  bool _isUpdatingAvatar = false;
  bool _isUpdatingPreference = false;
  List<Idea>? _myIdeas;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    try {
      final currentUser = await ref.read(currentUserProvider.future);
      final ideas = await ref.read(ideasRepositoryProvider).fetchIdeas(
            submitterId: currentUser.id,
            sort: IdeaSort.oldest,
          );
      if (!mounted) return;
      setState(() => _myIdeas = ideas);
    } catch (_) {
      // Best-effort — the stat tiles just show a dash if this fails.
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showApiError(Object error) => _showMessage(apiErrorMessage(error));

  Future<void> _saveName(AppUser user) async {
    final newName = _nameController.text.trim();
    if (newName.isEmpty || newName == user.name) {
      setState(() => _isEditingName = false);
      return;
    }

    setState(() => _isSavingName = true);
    final parts = newName.split(RegExp(r'\s+'));
    final firstName = parts.first;
    final lastName = parts.length > 1 ? parts.sublist(1).join(' ') : null;
    final authState = ClerkAuth.of(context, listen: false);
    try {
      await authState.updateUser(
        firstName: firstName,
        lastName: lastName,
      );
      // clerk_auth only sends the update when its (possibly stale, cached)
      // environment config says the field is editable — otherwise it
      // silently no-ops instead of throwing. Verify the change actually
      // landed on the Clerk user before claiming success.
      final applied = authState.client.user?.firstName == firstName &&
          authState.client.user?.lastName == lastName;
      if (!applied) {
        _showMessage(
          "Your name wasn't updated — try signing out and back in, then retry.",
        );
        return;
      }
      ref.invalidate(currentUserProvider);
      if (!mounted) return;
      setState(() => _isEditingName = false);
      _showMessage('Name updated.');
    } catch (e) {
      _showApiError(e);
    } finally {
      if (mounted) setState(() => _isSavingName = false);
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    if (bytes.length > _maxAvatarBytes) {
      _showMessage('Image must be 2MB or smaller.');
      return;
    }
    final mimeType = picked.mimeType ?? _mimeTypeForPath(picked.path) ?? 'image/jpeg';
    if (!_allowedAvatarMimeTypes.contains(mimeType)) {
      _showMessage('Unsupported image type. Allowed: PNG, JPEG, WebP.');
      return;
    }

    setState(() => _isUpdatingAvatar = true);
    try {
      await ref.read(meRepositoryProvider).uploadAvatar(mimeType, base64Encode(bytes));
      ref.invalidate(currentUserProvider);
      ref.read(avatarVersionProvider.notifier).state++;
      _showMessage('Profile photo updated.');
    } catch (e) {
      _showApiError(e);
    } finally {
      if (mounted) setState(() => _isUpdatingAvatar = false);
    }
  }

  Future<void> _removeAvatar() async {
    setState(() => _isUpdatingAvatar = true);
    try {
      await ref.read(meRepositoryProvider).deleteAvatar();
      ref.invalidate(currentUserProvider);
      ref.read(avatarVersionProvider.notifier).state++;
      _showMessage('Profile photo removed.');
    } catch (e) {
      _showApiError(e);
    } finally {
      if (mounted) setState(() => _isUpdatingAvatar = false);
    }
  }

  Future<void> _changeNotificationPreference(NotificationPreference preference) async {
    setState(() => _isUpdatingPreference = true);
    try {
      await ref.read(meRepositoryProvider).updateNotificationPreference(preference);
      ref.invalidate(currentUserProvider);
    } catch (e) {
      _showApiError(e);
    } finally {
      if (mounted) setState(() => _isUpdatingPreference = false);
    }
  }

  Future<void> _pickNotificationPreference(NotificationPreference current) async {
    final selected = await showModalBottomSheet<NotificationPreference>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<NotificationPreference>(
          groupValue: current,
          onChanged: (value) => Navigator.of(context).pop(value),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final preference in NotificationPreference.values)
                RadioListTile<NotificationPreference>(
                  title: Text(notificationPreferenceLabel(preference)),
                  value: preference,
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == current) return;
    _changeNotificationPreference(selected);
  }

  Future<void> _signOut() async {
    await ref.read(pushNotificationsServiceProvider).unregisterCurrentToken();
    if (!mounted) return;
    await ClerkAuth.of(context, listen: false).signOut();
    ref.invalidate(currentUserProvider);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final themeMode = ref.watch(themeModeProvider);
    final teamsAsync = ref.watch(teamsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: user == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _ProfileCard(
                  user: user,
                  teamName: _resolveTeamName(user.teamId, teamsAsync),
                  isEditingName: _isEditingName,
                  isSavingName: _isSavingName,
                  isUpdatingAvatar: _isUpdatingAvatar,
                  nameController: _nameController,
                  myIdeas: _myIdeas,
                  onStartEditName: () {
                    _nameController.text = user.name;
                    setState(() => _isEditingName = true);
                  },
                  onCancelEditName: () => setState(() => _isEditingName = false),
                  onSaveName: () => _saveName(user),
                  onAddPhoto: _pickAndUploadAvatar,
                  onRemovePhoto: _removeAvatar,
                  onTapNotifications: () => _pickNotificationPreference(user.notificationPreference),
                  isUpdatingPreference: _isUpdatingPreference,
                ),
                const SizedBox(height: 24),
                Text('Appearance', style: theme.textTheme.titleMedium),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Dark mode'),
                  value: themeMode == ThemeMode.dark,
                  onChanged: (isDark) {
                    ref
                        .read(themeModeProvider.notifier)
                        .setThemeMode(isDark ? ThemeMode.dark : ThemeMode.light);
                  },
                ),
                const SizedBox(height: 24),
                FilledButton.tonal(
                  onPressed: _signOut,
                  child: const Text('Sign out'),
                ),
              ],
            ),
    );
  }

  String? _resolveTeamName(String? teamId, AsyncValue<List<Team>> teamsAsync) {
    if (teamId == null) return null;
    final teams = teamsAsync.value;
    if (teams == null) return null;
    for (final team in teams) {
      if (team.id == teamId) return team.name;
    }
    return null;
  }
}

/// The profile card: cover banner, overlapping avatar, name/role/photo
/// actions, ideas-submitted/votes-received stats, and a read-only info
/// list — see the class doc on [ProfileScreen] for how this maps to web's
/// `Profile.tsx` / `.profile-card` styling in index.css.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.user,
    required this.teamName,
    required this.isEditingName,
    required this.isSavingName,
    required this.isUpdatingAvatar,
    required this.nameController,
    required this.myIdeas,
    required this.onStartEditName,
    required this.onCancelEditName,
    required this.onSaveName,
    required this.onAddPhoto,
    required this.onRemovePhoto,
    required this.onTapNotifications,
    required this.isUpdatingPreference,
  });

  final AppUser user;
  final String? teamName;
  final bool isEditingName;
  final bool isSavingName;
  final bool isUpdatingAvatar;
  final TextEditingController nameController;
  final List<Idea>? myIdeas;
  final VoidCallback onStartEditName;
  final VoidCallback onCancelEditName;
  final VoidCallback onSaveName;
  final VoidCallback onAddPhoto;
  final VoidCallback onRemovePhoto;
  final VoidCallback onTapNotifications;
  final bool isUpdatingPreference;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ideasSubmitted = myIdeas?.length;
    final votesReceived = myIdeas?.fold<int>(0, (sum, idea) => sum + idea.voteCount);

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              // Matches web's .profile-cover: a fixed dark-navy-to-blue
              // gradient, the same in both light and dark app themes.
              Container(
                height: _coverHeight,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0B1220), Color(0xFF1E3A8A), Color(0xFF2563EB)],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                top: _coverHeight - _avatarRadius,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: theme.cardColor, shape: BoxShape.circle),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      UserAvatarView(
                        userId: user.id,
                        name: user.name,
                        hasAvatar: user.hasAvatar,
                        radius: _avatarRadius,
                      ),
                      if (isUpdatingAvatar)
                        const CircleAvatar(
                          radius: _avatarRadius,
                          backgroundColor: Colors.black26,
                          child: CircularProgressIndicator(),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            // Top padding must clear the avatar's overlap: it's positioned
            // at (coverHeight - avatarRadius) and is (avatarRadius*2 + 8)
            // tall, so it overhangs this padding's box by
            // avatarRadius + 8 (48px) before any content can safely start —
            // see the Positioned avatar above. Without this, the name row
            // renders partially underneath the avatar instead of below it.
            padding: const EdgeInsets.fromLTRB(20, _avatarRadius + 8 + 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isEditingName)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nameController,
                          autofocus: true,
                          decoration: const InputDecoration(labelText: 'Name'),
                        ),
                      ),
                      IconButton(
                        icon: isSavingName
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check),
                        onPressed: isSavingName ? null : onSaveName,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: isSavingName ? null : onCancelEditName,
                      ),
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          user.name,
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        visualDensity: VisualDensity.compact,
                        onPressed: onStartEditName,
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Chip(
                      label: Text(roleLabel(user.role)),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    OutlinedButton(
                      onPressed: isUpdatingAvatar ? null : onAddPhoto,
                      child: Text(user.hasAvatar ? 'Change photo' : 'Add photo'),
                    ),
                    if (user.hasAvatar)
                      OutlinedButton(
                        onPressed: isUpdatingAvatar ? null : onRemovePhoto,
                        child: const Text('Remove'),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        value: ideasSubmitted?.toString() ?? '—',
                        label: 'Ideas submitted',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatTile(
                        value: votesReceived?.toString() ?? '—',
                        label: 'Votes received',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: theme.dividerColor),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      _InfoRow(label: 'Email', value: user.email),
                      _InfoRow(label: 'Role', value: roleLabel(user.role)),
                      _InfoRow(label: 'Team', value: teamName ?? 'No team assigned'),
                      _InfoRow(
                        label: 'Notifications',
                        value: notificationPreferenceLabel(user.notificationPreference),
                        onTap: onTapNotifications,
                        isLoading: isUpdatingPreference,
                        isLast: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(16),
        color: theme.scaffoldBackgroundColor,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.secondary,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.onTap,
    this.isLoading = false,
    this.isLast = false,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool isLoading;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: isLast ? null : Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 100,
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
              if (isLoading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (onTap != null)
                Icon(Icons.chevron_right, size: 18, color: theme.colorScheme.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

String? _mimeTypeForPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  return null;
}
