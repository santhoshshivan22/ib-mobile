import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api_client.dart';
import '../../../core/me_repository.dart';
import '../../../core/resources_repository.dart';
import '../../../models/idea_resource.dart';
import '../../../models/user.dart';

/// Idea detail's Resource Links section (PRD Phase 3, Step 3.3): plain URLs
/// to supporting research (docs, prior art, etc.), separate from the
/// full-file [DocumentsSection] — mirrors web's `IdeaResourceLinks.tsx`.
/// List is open to anyone who can view the idea; add is [canAdd]-gated
/// (submitter-or-`company_admin`); delete is per-link, adder-or-
/// `company_admin`, computed against the signed-in user — all re-checked
/// independently by the server regardless of what this hides.
class ResourceLinksSection extends ConsumerStatefulWidget {
  const ResourceLinksSection({
    super.key,
    required this.ideaId,
    required this.canAdd,
  });

  final String ideaId;
  final bool canAdd;

  @override
  ConsumerState<ResourceLinksSection> createState() => _ResourceLinksSectionState();
}

class _ResourceLinksSectionState extends ConsumerState<ResourceLinksSection> {
  final _urlController = TextEditingController();
  final _labelController = TextEditingController();

  List<IdeaResource>? _resources;
  String? _loadError;
  String? _actionError;
  bool _isSubmitting = false;
  String? _deletingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final resources = await ref.read(resourcesRepositoryProvider).fetchResources(widget.ideaId);
      if (!mounted) return;
      setState(() => _resources = resources);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = apiErrorMessage(e));
    }
  }

  Future<void> _submit() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _actionError = null;
    });
    try {
      final resource = await ref.read(resourcesRepositoryProvider).addResource(
            widget.ideaId,
            url: url,
            label: _labelController.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _resources = [...?_resources, resource];
        _urlController.clear();
        _labelController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _delete(IdeaResource resource) async {
    setState(() {
      _deletingId = resource.id;
      _actionError = null;
    });
    try {
      await ref.read(resourcesRepositoryProvider).deleteResource(widget.ideaId, resource.id);
      if (!mounted) return;
      setState(() => _resources = _resources?.where((r) => r.id != resource.id).toList());
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentUser = ref.watch(currentUserProvider).valueOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Resource Links', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        ..._buildList(theme, currentUser),
        if (_actionError != null) ...[
          const SizedBox(height: 8),
          Text(_actionError!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (widget.canAdd) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _urlController,
            enabled: !_isSubmitting,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'https://…',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _labelController,
            enabled: !_isSubmitting,
            decoration: const InputDecoration(
              labelText: 'Label (optional)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _isSubmitting || _urlController.text.trim().isEmpty ? null : _submit,
              child: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add link'),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildList(ThemeData theme, AppUser? currentUser) {
    if (_loadError != null) {
      return [
        Text(_loadError!, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _load, child: const Text('Retry')),
      ];
    }
    final resources = _resources;
    if (resources == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (resources.isEmpty) {
      return [Text('No research links added yet.', style: theme.textTheme.bodySmall)];
    }
    return resources.map((r) => _buildResource(r, theme, currentUser)).toList();
  }

  Widget _buildResource(IdeaResource resource, ThemeData theme, AppUser? currentUser) {
    final isDeleting = _deletingId == resource.id;
    final canDelete = currentUser != null &&
        (resource.addedBy == currentUser.id || currentUser.role == Role.companyAdmin);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.link, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => launchUrl(Uri.parse(resource.url), mode: LaunchMode.externalApplication),
                  child: Text(
                    resource.label?.isNotEmpty == true ? resource.label! : resource.url,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
                Text(
                  'added by ${resource.addedByName} · ${_formatDate(resource.createdAt)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (canDelete)
            isDeleting
                ? const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Remove',
                    onPressed: () => _delete(resource),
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
