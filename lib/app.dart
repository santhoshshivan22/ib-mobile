import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/navigation.dart';
import 'core/theme.dart';
import 'core/theme_provider.dart';
import 'features/auth/auth_gate.dart';

class IdeaBoardApp extends ConsumerWidget {
  const IdeaBoardApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return ClerkAuth(
      config: ClerkAuthConfig(
        publishableKey: dotenv.env['CLERK_PUBLISHABLE_KEY'] ?? '',
      ),
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        title: 'Idea Board',
        theme: buildLightTheme(),
        darkTheme: buildDarkTheme(),
        themeMode: themeMode,
        home: const AuthGate(),
      ),
    );
  }
}
