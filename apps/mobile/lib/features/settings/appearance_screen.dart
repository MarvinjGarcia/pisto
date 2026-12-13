import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/widgets/screen_title.dart';
import 'mascot_picker.dart';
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
        icon: LucideIcons.palette,
        title: 'Tema y modo',
        subtitle: 'Tema, modo y temporadas. Se guarda en este dispositivo.',
        child: AppearanceControls(theme: theme),
      ),
      const SettingsSection(
        icon: LucideIcons.pawPrint,
        title: 'Mascota',
        subtitle: 'Quién te acompaña en la app. Se guarda en este dispositivo.',
        child: MascotPicker(),
      ),
      const PrivacySection(),
    ],
  );
}
