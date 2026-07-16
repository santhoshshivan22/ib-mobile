import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/ideas_repository.dart';
import '../../core/me_repository.dart';
import '../../models/category.dart';
import '../../models/idea.dart';
import '../board/widgets/idea_card.dart';
import '../idea_detail/idea_detail_screen.dart';

/// My Ideas tab (PRD §11 Step 1.8): `GET /api/ideas?submitterId=<self>&sort=oldest`,
/// oldest first, reusing [IdeaCard] — the same list/detail wiring the Board
/// tab uses, just pre-filtered to the signed-in user's own submissions
/// (parity with web's `MyIdeas.tsx`).
class MyIdeasScreen extends ConsumerStatefulWidget {
  const MyIdeasScreen({super.key});

  @override
  ConsumerState<MyIdeasScreen> createState() => _MyIdeasScreenState();
}

class _MyIdeasScreenState extends ConsumerState<MyIdeasScreen> {
  List<Idea>? _ideas;
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final currentUser = await ref.read(currentUserProvider.future);
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final ideas = await ref.read(ideasRepositoryProvider).fetchIdeas(
            submitterId: currentUser.id,
            sort: IdeaSort.oldest,
          );
      if (!mounted) return;
      setState(() {
        _ideas = ideas;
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

  void _replaceIdea(Idea updated) {
    final ideas = _ideas;
    if (ideas == null) return;
    final index = ideas.indexWhere((i) => i.id == updated.id);
    if (index == -1) return;
    setState(() => ideas[index] = updated);
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final categoriesById = categoriesAsync.maybeWhen(
      data: (categories) => {for (final c in categories) c.id: c},
      orElse: () => const <String, Category>{},
    );

    return Scaffold(
      appBar: AppBar(title: const Text('My Ideas')),
      body: _buildBody(categoriesById),
    );
  }

  Widget _buildBody(Map<String, Category> categoriesById) {
    if (_isLoading && _ideas == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _ideas == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    final ideas = _ideas ?? const <Idea>[];
    if (ideas.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            Padding(
              padding: EdgeInsets.only(top: 80),
              child: Center(child: Text("You haven't submitted any ideas yet.")),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        itemCount: ideas.length,
        itemBuilder: (context, index) {
          final idea = ideas[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IdeaCard(
              idea: idea,
              category: idea.categoryId != null ? categoriesById[idea.categoryId] : null,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => IdeaDetailScreen(ideaId: idea.id)),
              ),
              onVoted: (updated) => _replaceIdea(updated),
            ),
          );
        },
      ),
    );
  }
}
