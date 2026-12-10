import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences key of the chosen theme: "system", "light" or "dark".
const kThemeModeKey = 'themeMode';

ThemeMode parseThemeMode(String? s) => switch (s) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

/// Reads the saved theme (system when none was saved or storage is unavailable).
Future<ThemeMode> loadThemeMode() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return parseThemeMode(prefs.getString(kThemeModeKey));
  } catch (_) {
    return ThemeMode.system;
  }
}

/// The theme loaded before the first frame (main overrides it), so the app never flashes the
/// other theme on start.
final initialThemeModeProvider = Provider<ThemeMode>((_) => ThemeMode.system);

/// The app's ThemeMode; changes are saved to SharedPreferences.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.read(initialThemeModeProvider);

  Future<void> set(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kThemeModeKey, mode.name);
  }

  /// Switches explicitly to the opposite of what is on screen ([current]), so "system" becomes
  /// a fixed choice after the first tap.
  Future<void> toggle(Brightness current) => set(current == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
