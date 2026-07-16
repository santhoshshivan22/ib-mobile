import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../me_repository.dart';

/// Shows a user's uploaded profile photo when they have one, otherwise
/// their initials — mirrors web's `UserAvatar.tsx`. Fetches bytes via
/// `GET /api/users/:id/avatar` through [avatarBytesProvider], since that
/// endpoint needs the auth header Dio attaches and so can't be used with a
/// bare network-image widget.
class UserAvatarView extends ConsumerWidget {
  const UserAvatarView({
    super.key,
    required this.userId,
    required this.name,
    required this.hasAvatar,
    this.radius = 20,
  });

  final String userId;
  final String name;
  final bool hasAvatar;
  final double radius;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts[1][0] : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!hasAvatar) {
      return CircleAvatar(radius: radius, child: Text(_initials));
    }
    final bytes = ref.watch(avatarBytesProvider(userId)).value;
    if (bytes == null) {
      return CircleAvatar(radius: radius, child: Text(_initials));
    }
    return CircleAvatar(radius: radius, backgroundImage: MemoryImage(bytes));
  }
}
