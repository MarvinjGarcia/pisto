import 'package:flutter/material.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/widgets/screen_title.dart';
import 'privacy_section.dart';
import 'settings_section.dart';
import 'theme_picker.dart';

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key, required this.theme});
  final ThemeController theme;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const ScreenTitle('Apariencia'),
      SettingsSection(
        first: true,
        icon: Icons.palette_outlined,
        title: 'Tema',
        subtitle: 'Se guarda en este dispositivo en cuanto lo eliges.',
        child: ThemePicker(theme: theme),
      ),
      const PrivacySection(),
    ],
  );
}
