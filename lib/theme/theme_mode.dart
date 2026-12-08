import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tokens.dart';

const _prefsKey = 'dark_mode';

/// True in dark mode. The app rebuilds when it changes.
final darkMode = ValueNotifier<bool>(false);

/// Loads the saved mode. Call once at startup, before the app is built.
Future<void> loadThemeMode() async {
  final prefs = await SharedPreferences.getInstance();
  final dark = prefs.getBool(_prefsKey) ?? false;
  Palette.dark = dark;
  darkMode.value = dark;
}

Future<void> setDarkMode(bool dark) async {
  // The palette must change before listeners rebuild with it.
  Palette.dark = dark;
  darkMode.value = dark;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_prefsKey, dark);
}

/// Sun / moon button at the top right of each tab: switches light and dark.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Palette.dark;
    return IconButton(
      onPressed: () => setDarkMode(!dark),
      tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
      icon: Icon(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
      color: dark ? Palette.accent2 : Palette.slate,
      style: IconButton.styleFrom(backgroundColor: Palette.surface),
    );
  }
}
