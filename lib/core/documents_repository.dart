import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/idea_document.dart';
import 'api_client.dart';
import 'me_repository.dart';

/// Wraps the idea-document-attachment endpoints under
/// `/api/ideas/:id/documents` — see
/// Feedback_Board/packages/shared/api-contract.md. Anyone who can view the
/// idea can list/download; upload is submitter-or-`company_admin` only,
/// delete is uploader-or-`company_admin` only — both re-checked
/// independently by the server regardless of client gating.
class DocumentsRepository {
  DocumentsRepository(this._client);

  final ApiClient _client;

  Future<List<IdeaDocument>> fetchDocuments(String ideaId) async {
    final response = await _client.get('/api/ideas/$ideaId/documents');
    final data = response.data['data'] as List<dynamic>;
    return data.map((e) => IdeaDocument.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<IdeaDocument> uploadDocument(
    String ideaId, {
    required String filename,
    required String mimeType,
    required String dataBase64,
  }) async {
    final response = await _client.post(
      '/api/ideas/$ideaId/documents',
      data: {'filename': filename, 'mimeType': mimeType, 'dataBase64': dataBase64},
    );
    final data = response.data['data'] as Map<String, dynamic>;
    return IdeaDocument.fromJson(data);
  }

  Future<Uint8List> downloadDocument(String ideaId, String documentId) async {
    final response = await _client.getBytes('/api/ideas/$ideaId/documents/$documentId/download');
    return Uint8List.fromList(response.data ?? const []);
  }

  Future<void> deleteDocument(String ideaId, String documentId) async {
    await _client.delete('/api/ideas/$ideaId/documents/$documentId');
  }
}

final documentsRepositoryProvider = Provider<DocumentsRepository>(
  (ref) => DocumentsRepository(ref.watch(apiClientProvider)),
);
