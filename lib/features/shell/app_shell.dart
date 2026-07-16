import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notifications_repository.dart';
import '../board/board_screen.dart';
import '../my_ideas/my_ideas_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';

/// Bottom-nav skeleton per PRD §7. Mobile treats every signed-in account as
/// a plain member — no Admin tab, no elevated-role screens. Teams,
/// Categories, Users, Pending Approvals, Merge/Re-tag, and Export are
/// web-only; a `team_lead`/`company_admin` who wants those still uses the
/// web app.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final unreadCount = ref.watch(
      notificationsControllerProvider.select((s) => s.unreadCount),
    );

    final tabs = [
      const _Tab(label: 'Board', icon: Icons.dashboard_outlined, screen: BoardScreen()),
      const _Tab(label: 'My Ideas', icon: Icons.person_outline, screen: MyIdeasScreen()),
      _Tab(
        label: 'Notifications',
        icon: Icons.notifications_none,
        screen: const NotificationsScreen(),
        badgeCount: unreadCount,
      ),
      const _Tab(label: 'Profile', icon: Icons.account_circle_outlined, screen: ProfileScreen()),
    ];

    final index = _index.clamp(0, tabs.length - 1);

    return Scaffold(
      body: tabs[index].screen,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final tab in tabs)
            NavigationDestination(
              icon: Badge(
                isLabelVisible: tab.badgeCount > 0,
                label: Text(tab.badgeCount > 9 ? '9+' : '${tab.badgeCount}'),
                child: Icon(tab.icon),
              ),
              label: tab.label,
            ),
        ],
      ),
    );
  }
}

class _Tab {
  const _Tab({
    required this.label,
    required this.icon,
    required this.screen,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final Widget screen;
  final int badgeCount;
}
