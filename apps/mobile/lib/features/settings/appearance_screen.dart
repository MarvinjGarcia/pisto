import 'package:flutter/material.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/widgets/screen_title.dart';
import 'privacy_section.dart';

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key, required this.theme});
  final ThemeController theme;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const ScreenTitle('Apariencia'),
      const SizedBox(height: 16),
      const Text('La preferencia se guarda en este dispositivo.'),
      const SizedBox(height: 20),
      DropdownButtonFormField<ThemeMode>(
        initialValue: theme.mode,
        decoration: const InputDecoration(labelText: 'Tema'),
        items: const [
          DropdownMenuItem(value: ThemeMode.system, child: Text('Sistema')),
          DropdownMenuItem(value: ThemeMode.light, child: Text('Claro')),
          DropdownMenuItem(value: ThemeMode.dark, child: Text('Oscuro')),
        ],
        onChanged: (value) {
          if (value != null) theme.setMode(value);
        },
      ),
      const SizedBox(height: 28),
      const PrivacySection(),
    ],
  );
}
