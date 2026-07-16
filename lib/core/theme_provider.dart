import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _themeModeKey = 'themeMode';

/// Overridden in main() with the real instance loaded before `runApp`, so
/// [themeModeProvider] can read the persisted choice synchronously on its
/// first build rather than needing an async gate around the whole app.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden in main()'),
);

ThemeMode _themeModeFromJson(String? value) => switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

String _themeModeToJson(ThemeMode mode) => switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };

/// Purely a client-side preference (PRD §8.9 / mobile Step 1.10) — no API
/// call involved. Persisted via shared_preferences so it survives restarts.
class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController(this._prefs) : super(_themeModeFromJson(_prefs.getString(_themeModeKey)));

  final SharedPreferences _prefs;

  void setThemeMode(ThemeMode mode) {
    state = mode;
    _prefs.setString(_themeModeKey, _themeModeToJson(mode));
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeController, ThemeMode>(
  (ref) => ThemeModeController(ref.watch(sharedPreferencesProvider)),
);
