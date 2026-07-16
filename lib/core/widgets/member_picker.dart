import 'package:flutter/material.dart';

import '../../models/directory_user.dart';
import 'user_avatar_view.dart';

/// Search-and-add control backing the "add a collaborator" flow — mirrors
/// web's `MemberPicker.tsx`. Filters [directory] by name/username against the
/// search box, excluding [excludeUserIds], and calls [onAdd] when a result is
/// tapped. Shared between the idea detail Members section (which adds
/// immediately via the API) and the New Idea form (which stages picks
/// locally until the idea being created actually has an id).
class MemberPicker extends StatefulWidget {
  const MemberPicker({
    super.key,
    required this.directory,
    required this.excludeUserIds,
    required this.onAdd,
    this.isAdding = false,
  });

  final List<DirectoryUser> directory;
  final Set<String> excludeUserIds;
  final ValueChanged<DirectoryUser> onAdd;
  final bool isAdding;

  @override
  State<MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends State<MemberPicker> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final candidates = widget.directory
        .where((u) => !widget.excludeUserIds.contains(u.id))
        .where((u) =>
            query.isEmpty ||
            u.name.toLowerCase().contains(query) ||
            u.username.toLowerCase().contains(query))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          enabled: !widget.isAdding,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Add a member',
            hintText: 'Search by name or username…',
            border: OutlineInputBorder(),
            isDense: true,
            prefixIcon: Icon(Icons.search),
          ),
        ),
        if (query.isNotEmpty) ...[
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: candidates.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No matching users.'),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: candidates.length,
                    itemBuilder: (context, index) {
                      final user = candidates[index];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: UserAvatarView(
                          userId: user.id,
                          name: user.name,
                          hasAvatar: user.hasAvatar,
                          radius: 16,
                        ),
                        title: Text(user.name),
                        subtitle: Text('@${user.username}'),
                        trailing: widget.isAdding
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.add),
                        onTap: widget.isAdding
                            ? null
                            : () {
                                _searchController.clear();
                                setState(() {});
                                widget.onAdd(user);
                              },
                      );
                    },
                  ),
          ),
        ],
      ],
    );
  }
}
