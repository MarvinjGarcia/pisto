import 'package:flutter/material.dart';

import '../../core/mascot/mascot.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/screen_title.dart';
import 'group_title.dart';
import 'mascot_picker.dart';
import 'theme_picker.dart';

/// «Papel · Navidad»: el tema de color y, si hay una puesta, la temporada.
String appearanceSummary(ThemeController theme) =>
    [theme.theme.name, ?theme.season?.name].join(' · ');

/// «Apariencia»: cómo se ve Pisto en este teléfono. Todo a la vista y cada opción
/// con la pinta de lo que hace; la app entera cambia al tocarla, así que no hace
/// falta una muestra aparte.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key, required this.theme, this.mascots});
  final ThemeController theme;

  /// Sin él, la mascota de la app.
  final MascotStore? mascots;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
    children: [
      const ScreenTitle('Apariencia'),
      const SizedBox(height: 18),
      AppearanceControls(theme: theme),
      const SizedBox(height: 26),
      const GroupTitle('Mascota'),
      MascotPicker(store: mascots),
      const SizedBox(height: 22),
      Text(
        'Se guarda en este teléfono.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ],
  );
}
