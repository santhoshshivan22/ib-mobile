import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api_client.dart';
import '../../../core/documents_repository.dart';
import '../../../core/me_repository.dart';
import '../../../models/idea_document.dart';
import '../../../models/user.dart';

const _maxDocumentBytes = 8 * 1024 * 1024;

const _mimeTypesByExtension = {
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'txt': 'text/plain',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
};

/// Idea detail's Documents section (PRD Phase 3, Step 3.2): the full
/// write-up an idea's submitter can attach as a real file, distinct from the
/// short `Idea.description` summary — mirrors web's `IdeaDocuments.tsx`.
/// List/download is open to anyone who can view the idea; upload is
/// [canAdd]-gated (submitter-or-`company_admin`); delete is per-document,
/// uploader-or-`company_admin`, computed against the signed-in user — all
/// re-checked independently by the server regardless of what this hides.
class DocumentsSection extends ConsumerStatefulWidget {
  const DocumentsSection({
    super.key,
    required this.ideaId,
    required this.canAdd,
  });

  final String ideaId;
  final bool canAdd;

  @override
  ConsumerState<DocumentsSection> createState() => _DocumentsSectionState();
}

class _DocumentsSectionState extends ConsumerState<DocumentsSection> {
  List<IdeaDocument>? _documents;
  String? _loadError;
  String? _actionError;
  bool _isUploading = false;
  String? _downloadingId;
  String? _deletingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final documents = await ref.read(documentsRepositoryProvider).fetchDocuments(widget.ideaId);
      if (!mounted) return;
      setState(() => _documents = documents);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = apiErrorMessage(e));
    }
  }

  Future<void> _pickAndUpload() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: _mimeTypesByExtension.keys.toList(),
      withData: true,
    );
    final picked = result?.files.single;
    final bytes = picked?.bytes;
    if (picked == null || bytes == null) return;

    setState(() => _actionError = null);

    if (bytes.isEmpty || bytes.length > _maxDocumentBytes) {
      setState(() => _actionError = 'File must be between 1 byte and 8MB.');
      return;
    }
    final extension = picked.extension?.toLowerCase();
    final mimeType = extension != null ? _mimeTypesByExtension[extension] : null;
    if (mimeType == null) {
      setState(() {
        _actionError = 'Unsupported file type. Allowed: PDF, Word, plain text, PNG, JPEG.';
      });
      return;
    }

    setState(() => _isUploading = true);
    try {
      final document = await ref.read(documentsRepositoryProvider).uploadDocument(
            widget.ideaId,
            filename: picked.name,
            mimeType: mimeType,
            dataBase64: base64Encode(bytes),
          );
      if (!mounted) return;
      setState(() => _documents = [...?_documents, document]);
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _download(IdeaDocument document) async {
    setState(() {
      _downloadingId = document.id;
      _actionError = null;
    });
    try {
      final bytes =
          await ref.read(documentsRepositoryProvider).downloadDocument(widget.ideaId, document.id);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, name: document.filename, mimeType: document.mimeType)],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionError = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _downloadingId = null);
    }
  }

  Future<void> _delete(IdeaDocument document) async {
    setState(() {
      _deletingId = document.id;
      _actionError = null;
    });
    try {
      await ref.read(documentsRepositoryProvider).deleteDocument(widget.ideaId, document.id);
      if (!mounted) return;
      setState(() => _documents = _documents?.where((d) => d.id != document.id).toList());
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
        Text('Documents', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        ..._buildList(theme, currentUser),
        if (_actionError != null) ...[
          const SizedBox(height: 8),
          Text(_actionError!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (widget.canAdd) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _isUploading ? null : _pickAndUpload,
            icon: _isUploading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.upload_file_outlined),
            label: const Text('Upload document'),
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
    final documents = _documents;
    if (documents == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (documents.isEmpty) {
      return [Text('No documents yet.', style: theme.textTheme.bodySmall)];
    }
    return documents.map((d) => _buildDocument(d, theme, currentUser)).toList();
  }

  Widget _buildDocument(IdeaDocument document, ThemeData theme, AppUser? currentUser) {
    final isDownloading = _downloadingId == document.id;
    final isDeleting = _deletingId == document.id;
    final canDelete = currentUser != null &&
        (document.uploadedBy == currentUser.id || currentUser.role == Role.companyAdmin);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          const Icon(Icons.insert_drive_file_outlined, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(document.filename, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text(
                  '${_formatBytes(document.sizeBytes)} · uploaded by ${document.uploadedByName}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          isDownloading
              ? const Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.download_outlined, size: 20),
                  tooltip: 'Download',
                  onPressed: () => _download(document),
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
                    tooltip: 'Delete',
                    onPressed: () => _delete(document),
                  ),
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
