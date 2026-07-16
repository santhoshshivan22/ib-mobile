import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/ideas_repository.dart';
import '../../core/teams_repository.dart';
import '../../models/category.dart';
import '../../models/idea.dart';
import '../../models/team.dart';
import '../idea_detail/idea_detail_screen.dart';
import 'new_idea_screen.dart';
import 'widgets/idea_card.dart';

// Wraps the status bottom sheet's picked value so a real pick of "All
// statuses" (IdeaStatus? == null) can be told apart from the sheet being
// dismissed without choosing (the awaited Future also resolves to null in
// that case) — same ambiguity `_allCategoriesValue` works around for the
// category sheet, just via a wrapper here since `null` is itself a valid
// IdeaStatus? value.
class _StatusPick {
  const _StatusPick(this.status);
  final IdeaStatus? status;
}

/// Board tab (PRD §8.1 Step 1.1): `GET /api/ideas` list with server-side
/// search/status/category filtering and pull-to-refresh. The endpoint
/// returns its full filtered result in one response — see
/// [IdeasRepository] — so there is no infinite scroll to build here.
class BoardScreen extends ConsumerStatefulWidget {
  const BoardScreen({super.key});

  @override
  ConsumerState<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends ConsumerState<BoardScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  String _search = '';
  IdeaStatus? _status;
  String? _categoryId;
  String? _teamId;
  IdeaSort _sort = IdeaSort.votes;

  // Matches web's `isDateSort` in Board.tsx — `sort` is one underlying
  // value, but the UI splits it across two independent pickers ("Sort by"
  // vs. "Date order"), so each needs to know whether it's the one
  // currently holding the active value or should show its placeholder.
  bool get _isDateSort => _sort == IdeaSort.newest || _sort == IdeaSort.oldest;

  List<Idea>? _ideas;
  String? _error;
  bool _isLoading = true;

  // Guards against out-of-order responses: a fast-typing user (or a slow
  // network) can have an older request's response land after a newer one's.
  // Only the response matching the most recently *sent* request is applied.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final ideas = await ref.read(ideasRepositoryProvider).fetchIdeas(
            search: _search,
            status: _status,
            categoryId: _categoryId,
            teamId: _teamId,
            sort: _sort,
          );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _ideas = ideas;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = apiErrorMessage(e);
        _isLoading = false;
      });
    }
  }

  /// Keeps a single card's row in sync after a vote's optimistic bump,
  /// server response, or rollback — see [VoteButton] — without re-fetching
  /// the whole filtered list.
  void _replaceIdea(Idea updated) {
    final ideas = _ideas;
    if (ideas == null) return;
    final index = ideas.indexWhere((i) => i.id == updated.id);
    if (index == -1) return;
    setState(() => ideas[index] = updated);
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _search = value.trim();
      _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categoriesAsync = ref.watch(categoriesProvider);
    final categoriesById = categoriesAsync.maybeWhen(
      data: (categories) => {for (final c in categories) c.id: c},
      orElse: () => const <String, Category>{},
    );
    final teamsAsync = ref.watch(teamsProvider);
    final teamsById = teamsAsync.maybeWhen(
      data: (teams) => {for (final t in teams) t.id: t},
      orElse: () => const <String, Team>{},
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Matches web's sidebar__brand: the same trinos-logo.png paired
            // with "TRINOS IB" (AppShell.tsx's TrinosLogo + brand-name span)
            // — on web the logo sits beside the brand name only, not the
            // topbar subtitle below, so the logo is only centered against
            // this single title line here too.
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // trinos-logo.png is 455x549 (not square) — BoxFit.contain
                // keeps its proportions instead of squishing it into a
                // square box.
                Image.asset(
                  'assets/images/trinos-logo.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.contain,
                ),
                const SizedBox(width: 8),
                // Matches web's .topbar__title (index.css): 1.5rem / 600.
                Text(
                  'TRINOS IB',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            // Matches web's .topbar__subtitle: 0.9rem, var(--color-muted).
            Text(
              'Submit, discuss, and vote on ideas across the company.',
              style: TextStyle(fontSize: 14, color: theme.colorScheme.secondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: Column(
        // Column defaults to centering shrink-wrapped children (Text, Wrap)
        // on its cross axis — without this, the count text and filter
        // chips below drift to the middle instead of lining up with the
        // search field's left edge above them (TextField fills full width
        // regardless of this setting, which is why it looked fine).
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: const InputDecoration(
                hintText: 'Search by title, description, or name…',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              _isLoading ? 'Loading…' : '${_ideas?.length ?? 0} ideas',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          SizedBox(
            // Matches web's `.select-input` (index.css): each filter is its
            // own individually-bordered, rounded, filled box showing just
            // the current value (no separate label, no leading icon) with
            // a dropdown-style trailing chevron. Kept on one horizontally
            // scrollable line (swipe to see the rest) rather than wrapping
            // or stacking, since mobile has no room to show web's five
            // side-by-side selects at once.
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _SelectBox(
                  value: _status == null ? 'All statuses' : ideaStatusLabel(_status!),
                  onTap: _pickStatus,
                ),
                const SizedBox(width: 8),
                categoriesAsync.when(
                  data: (categories) => _SelectBox(
                    value: _categoryId == null
                        ? 'All categories'
                        : categoriesById[_categoryId]?.name ?? 'All categories',
                    onTap: () => _pickCategory(categories),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
                const SizedBox(width: 8),
                teamsAsync.when(
                  data: (teams) => _SelectBox(
                    value: _teamId == null ? 'All teams' : teamsById[_teamId]?.name ?? 'All teams',
                    onTap: () => _pickTeam(teams),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
                const SizedBox(width: 8),
                _SelectBox(
                  value: _isDateSort ? 'Sort by…' : ideaSortLabel(_sort),
                  onTap: _pickSortBy,
                ),
                const SizedBox(width: 8),
                _SelectBox(
                  value: _isDateSort ? ideaSortLabel(_sort) : 'Date order',
                  onTap: _pickDateOrder,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildBody(categoriesById)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openNewIdeaForm,
        tooltip: 'New idea',
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _pickStatus() async {
    final selected = await showModalBottomSheet<_StatusPick>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<IdeaStatus?>(
          groupValue: _status,
          onChanged: (value) => Navigator.of(context).pop(_StatusPick(value)),
          child: ListView(
            shrinkWrap: true,
            children: [
              const RadioListTile<IdeaStatus?>(
                title: Text('All statuses'),
                value: null,
              ),
              for (final s in IdeaStatus.values)
                RadioListTile<IdeaStatus?>(
                  title: Text(ideaStatusLabel(s)),
                  value: s,
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null) return;
    if (selected.status == _status) return;
    setState(() => _status = selected.status);
    _load();
  }

  // Bottom sheet dismissal (tap outside/back) also resolves the awaited
  // future to `null`, indistinguishable from a real value — so "All
  // categories" is represented by this sentinel instead of null, keeping
  // "closed without choosing" (a true `null`) a separate, no-op case.
  static const _allCategoriesValue = '__all__';

  Future<void> _pickCategory(List<Category> categories) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<String>(
          groupValue: _categoryId ?? _allCategoriesValue,
          onChanged: (value) => Navigator.of(context).pop(value),
          child: ListView(
            shrinkWrap: true,
            children: [
              const RadioListTile<String>(
                title: Text('All categories'),
                value: _allCategoriesValue,
              ),
              for (final category in categories)
                RadioListTile<String>(
                  title: Text(category.name),
                  value: category.id,
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null) return;
    final newCategoryId = selected == _allCategoriesValue ? null : selected;
    if (newCategoryId == _categoryId) return;
    setState(() => _categoryId = newCategoryId);
    _load();
  }

  // Bottom sheet dismissal (tap outside/back) also resolves the awaited
  // future to `null`, indistinguishable from a real value — so "All teams"
  // is represented by this sentinel instead of null, same pattern as
  // `_allCategoriesValue`. Unlike web (which only shows this filter to
  // `isAdmin` — see Board.tsx), it's offered to every account here: PRD §7
  // rules out branching mobile's UI by role at all, so "everyone gets it"
  // is the compliant way to add a capability web restricts to admins,
  // rather than singling out a role.
  static const _allTeamsValue = '__all__';

  Future<void> _pickTeam(List<Team> teams) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<String>(
          groupValue: _teamId ?? _allTeamsValue,
          onChanged: (value) => Navigator.of(context).pop(value),
          child: ListView(
            shrinkWrap: true,
            children: [
              const RadioListTile<String>(
                title: Text('All teams'),
                value: _allTeamsValue,
              ),
              for (final team in teams)
                RadioListTile<String>(
                  title: Text(team.name),
                  value: team.id,
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null) return;
    final newTeamId = selected == _allTeamsValue ? null : selected;
    if (newTeamId == _teamId) return;
    setState(() => _teamId = newTeamId);
    _load();
  }

  Future<void> _pickSortBy() async {
    final selected = await showModalBottomSheet<IdeaSort?>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        // Nullable so "nothing selected" (groupValue null, while a Date
        // order value is active) is representable — using one of this
        // sheet's own real options as a stand-in would wrongly show it as
        // checked. Matches web's `value={isDateSort ? '' : sort}`, where ''
        // likewise matches none of SORT_OPTIONS.
        child: RadioGroup<IdeaSort?>(
          groupValue: _isDateSort ? null : _sort,
          onChanged: (value) => Navigator.of(context).pop(value),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final sort in [IdeaSort.votes, IdeaSort.votesWeek, IdeaSort.discussed])
                RadioListTile<IdeaSort?>(
                  title: Text(ideaSortLabel(sort)),
                  value: sort,
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == _sort) return;
    setState(() => _sort = selected);
    _load();
  }

  Future<void> _pickDateOrder() async {
    final selected = await showModalBottomSheet<IdeaSort?>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<IdeaSort?>(
          groupValue: _isDateSort ? _sort : null,
          onChanged: (value) => Navigator.of(context).pop(value),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final sort in [IdeaSort.newest, IdeaSort.oldest])
                RadioListTile<IdeaSort?>(
                  title: Text(ideaSortLabel(sort)),
                  value: sort,
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == _sort) return;
    setState(() => _sort = selected);
    _load();
  }

  Future<void> _openNewIdeaForm() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>?>(
      MaterialPageRoute(builder: (_) => const NewIdeaScreen()),
    );
    if (result?['created'] == true) {
      _load();
      final warning = result?['warning'] as String?;
      if (warning != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(warning)));
      }
    }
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
              child: Center(child: Text('No ideas match these filters yet.')),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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

/// Mirrors web's `.select-input` (index.css, `.toolbar__filters` variant):
/// a rounded, bordered, filled box holding just the current value — no
/// separate label, no leading icon — with a dropdown-style trailing
/// chevron. Tapping opens that filter's picker sheet, standing in for the
/// native `<select>` web uses.
class _SelectBox extends StatelessWidget {
  const _SelectBox({required this.value, required this.onTap});

  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.cardColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            border: Border.all(color: theme.dividerColor),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value, style: theme.textTheme.bodyMedium),
              const SizedBox(width: 6),
              Icon(Icons.keyboard_arrow_down, size: 20, color: theme.colorScheme.secondary),
            ],
          ),
        ),
      ),
    );
  }
}
