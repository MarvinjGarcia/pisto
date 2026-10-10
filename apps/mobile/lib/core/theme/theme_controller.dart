import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'semantic_colors.dart';

class ThemeController extends ChangeNotifier {
  ThemeController({ThemeMode initial = ThemeMode.system, this.persist = true})
    : mode = initial;
  final bool persist;
  ThemeMode mode;
  late final _preferences = SharedPreferencesAsync();
  Future<void> load() async {
    try {
      final saved = await _preferences.getString('money-manager.theme');
      mode = ThemeMode.values.firstWhere(
        (value) => value.name == saved,
        orElse: () => ThemeMode.system,
      );
    } catch (_) {
      /* Theme remains available when preferences storage fails. */
    }
  }

  Future<void> setMode(ThemeMode value) async {
    mode = value;
    notifyListeners();
    if (persist) {
      try {
        await _preferences.setString('money-manager.theme', value.name);
      } catch (_) {}
    }
  }
}

ThemeData moneyTheme(Brightness brightness) => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF4F46E5),
    brightness: brightness,
  ),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(),
  ),
  extensions: [
    brightness == Brightness.dark ? PistoColors.dark : PistoColors.light,
  ],
);
