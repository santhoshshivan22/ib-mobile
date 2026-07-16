import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/flag.dart';
import '../api_client.dart';
import '../flags_repository.dart';

/// 🚩 report-this-idea dialog, shared by `IdeaCard` and `IdeaDetailScreen` —
/// mirrors web's `IdeaCard.tsx` flag modal (reason textarea, submit disabled
/// until non-empty). Returns `true` if the flag was created, so the caller
/// can show its own "Reported to moderators." snackbar; `false`/`null` if
/// cancelled. Only creates the flag — the moderation queue that acts on it
/// is `team_lead`/`company_admin`-only and stays web-only (mobile PRD §8.6).
Future<bool?> showReportIdeaDialog(BuildContext context, String ideaId) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _ReportIdeaDialog(ideaId: ideaId),
  );
}

class _ReportIdeaDialog extends ConsumerStatefulWidget {
  const _ReportIdeaDialog({required this.ideaId});

  final String ideaId;

  @override
  ConsumerState<_ReportIdeaDialog> createState() => _ReportIdeaDialogState();
}

class _ReportIdeaDialogState extends ConsumerState<_ReportIdeaDialog> {
  final _reasonController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reasonController.text.trim();
    if (reason.isEmpty || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await ref.read(flagsRepositoryProvider).createFlag(
            contentType: FlagContentType.idea,
            contentId: widget.ideaId,
            reason: reason,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Report this idea'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Why are you reporting this?'),
          const SizedBox(height: 8),
          TextField(
            controller: _reasonController,
            autofocus: true,
            enabled: !_isSubmitting,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting || _reasonController.text.trim().isEmpty ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Report'),
        ),
      ],
    );
  }
}
