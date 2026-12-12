import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/season_calendar.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/theme/tokens.g.dart';

/// Todo lo de la apariencia: el tema de color, el modo y las temporadas.
class AppearanceControls extends StatelessWidget {
  const AppearanceControls({super.key, required this.theme});
  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tema', style: text.labelLarge),
        const SizedBox(height: 10),
        PalettePicker(theme: theme),
        const SizedBox(height: 22),
        Text('Modo', style: text.labelLarge),
        const SizedBox(height: 10),
        ThemePicker(theme: theme),
        const SizedBox(height: 22),
        Text('Temporada', style: text.labelLarge),
        const SizedBox(height: 10),
        SeasonPicker(theme: theme),
      ],
    );
  }
}

/// El tema de color (Papel, Grafito, Bosque…) como miniaturas de la app en sus
/// colores, en el modo que se está viendo. Se elige viendo cómo queda.
class PalettePicker extends StatelessWidget {
  const PalettePicker({super.key, required this.theme});
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: theme,
    builder: (context, _) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final chosen = theme.theme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final (index, option) in PistoTokens.themes.indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                Expanded(
                  child: _Option(
                    label: option.name,
                    semantics: 'Tema ${option.name}',
                    selected: option.id == theme.palette,
                    preview: _Mock(palette: dark ? option.dark : option.light),
                    onTap: () {
                      if (option.id == theme.palette) return;
                      Haptics.selection();
                      theme.setPalette(option.id);
                    },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            chosen.description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    },
  );
}

/// El modo (Sistema, Claro, Oscuro) como un control segmentado: una ficha
/// que se desliza con un resorte hasta el elegido. Sin miniaturas, para que no
/// repita el selector de tema de arriba.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key, required this.theme});
  final ThemeController theme;

  static const _modes = [
    (ThemeMode.system, 'Sistema', LucideIcons.sunMoon),
    (ThemeMode.light, 'Claro', LucideIcons.sun),
    (ThemeMode.dark, 'Oscuro', LucideIcons.moon),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: theme,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      final p = theme.paletteFor(Theme.of(context).brightness);
      final chosen = _modes.indexWhere((m) => m.$1 == theme.mode);
      return Container(
        height: 50,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: p.surfaceMuted,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              alignment: Alignment(chosen - 1.0, 0),
              duration: motionDuration(context, PistoMotion.springDuration),
              curve: PistoMotion.spring,
              child: FractionallySizedBox(
                widthFactor: 1 / _modes.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.line),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final (index, (mode, label, icon)) in _modes.indexed)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: index == chosen,
                      label: 'Modo $label',
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (theme.mode == mode) return;
                          Haptics.selection();
                          theme.setMode(mode);
                        },
                        child: _Segment(
                          label: label,
                          icon: icon,
                          selected: index == chosen,
                          color: index == chosen
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final duration = motionDuration(context, PistoMotion.standard);
    return Center(
      // Con letra grande se encoge, no se sale.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: color),
              duration: duration,
              builder: (context, value, _) =>
                  Icon(icon, size: 18, color: value),
            ),
            const SizedBox(width: 6),
            AnimatedDefaultTextStyle(
              duration: duration,
              style: Theme.of(context).textTheme.labelLarge!.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(label, maxLines: 1),
            ),
          ],
        ),
      ),
    );
  }
}

/// La temporada como fichas redondas en su color de acción, cada una con su
/// símbolo (bandera, estrella, sol; «Ninguna» es el color del tema), y debajo
/// «Según el calendario». Elegir una a mano la deja puesta, sea la fecha que
/// sea; con el calendario se pone sola en su fecha. La que toca hoy lleva un
/// calendarito.
class SeasonPicker extends StatelessWidget {
  const SeasonPicker({super.key, required this.theme});
  final ThemeController theme;

  /// El nombre corto para la ficha; el completo va en la descripción.
  static String _short(PistoSeasonTokens season) => switch (season.id) {
    'patrio' => 'Patrio',
    'verano' => 'Verano',
    _ => season.name,
  };

  static IconData _icon(String? id) => switch (id) {
    null => LucideIcons.palette,
    'patrio' => LucideIcons.flag,
    'navidad' => LucideIcons.star,
    'verano' => LucideIcons.sun,
    _ => LucideIcons.sparkles,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: theme,
    builder: (context, _) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final base = dark ? theme.theme.dark : theme.theme.light;
      final shown = theme.season;
      final today = theme.seasonToday;
      final auto = theme.seasonFollowsCalendar;
      final muted = Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
      final options = <(PistoSeasonTokens?, String)>[
        (null, 'Ninguna'),
        for (final season in PistoTokens.seasons) (season, _short(season)),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final (season, label) in options)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final colors = season == null
                          ? base
                          : (dark ? season.dark : season.light).apply(base);
                      return _SeasonCoin(
                        label: label,
                        semantics: season == null
                            ? 'Sin temporada'
                            : 'Temporada ${season.name}',
                        icon: _icon(season?.id),
                        color: colors.action,
                        onColor: colors.onAction,
                        selected: season?.id == shown?.id,
                        today: season != null && season.id == today?.id,
                        onTap: () {
                          if (!auto && season?.id == shown?.id) return;
                          Haptics.selection();
                          theme.setSeason(season?.id);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: motionDuration(context, PistoMotion.fast),
            child: Text(
              shown == null
                  ? 'El color de acción es el del tema.'
                  : '${shown.description} ${seasonWhen(shown)}.',
              key: ValueKey(shown?.id),
              textAlign: TextAlign.center,
              style: muted,
            ),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Según el calendario',
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              auto
                  ? (today == null
                        ? 'Hoy no toca ninguna. Se pondrá sola en su fecha.'
                        : 'Hoy toca ${today.name}. Cambia sola en su fecha.')
                  : (shown == null
                        ? 'Sin temporada. Actívalo para que se ponga sola en su fecha.'
                        : '${shown.name} se queda puesta. Actívalo para que cambie sola en su fecha.'),
              style: muted,
            ),
            value: auto,
            onChanged: theme.setSeasonFollowsCalendar,
          ),
          // El icono del launcher sigue a la temporada (core/brand/app_icon.dart).
          if (Theme.of(context).platform == TargetPlatform.android)
            Text(
              'El icono de Pisto en tu teléfono se viste igual. Si cambias la '
              'temporada aquí, el icono cambia unos minutos después de salir de '
              'la app.',
              style: muted,
            ),
        ],
      );
    },
  );
}

/// Una ficha de temporada: un círculo en su color con su símbolo. La elegida
/// lleva un aro de tinta y se asienta con un resorte.
class _SeasonCoin extends StatelessWidget {
  const _SeasonCoin({
    required this.label,
    required this.semantics,
    required this.icon,
    required this.color,
    required this.onColor,
    required this.selected,
    required this.today,
    required this.onTap,
  });
  final String label, semantics;
  final IconData icon;
  final Color color, onColor;
  final bool selected, today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: today ? '$semantics, la de hoy' : semantics,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: motionDuration(context, PistoMotion.standard),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? scheme.onSurface : Colors.transparent,
                  width: 2,
                ),
              ),
              child: AnimatedScale(
                scale: selected ? 1 : .88,
                duration: motionDuration(context, PistoMotion.springDuration),
                curve: PistoMotion.spring,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 24, color: onColor),
                    ),
                    if (today)
                      Positioned(
                        right: -3,
                        top: -3,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Icon(
                            LucideIcons.calendarCheck,
                            size: 12,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.semantics,
    required this.selected,
    required this.preview,
    required this.onTap,
  });
  final String label, semantics;
  final bool selected;
  final Widget preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedScale(
              scale: selected ? 1 : .96,
              duration: motionDuration(context, PistoMotion.springDuration),
              curve: PistoMotion.spring,
              child: AnimatedContainer(
                duration: motionDuration(context, PistoMotion.standard),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected ? scheme.onSurface : scheme.outlineVariant,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(aspectRatio: .78, child: preview),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: motionDuration(context, PistoMotion.fast),
                  child: selected
                      ? Padding(
                          key: const ValueKey('on'),
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            LucideIcons.circleCheckBig,
                            size: 16,
                            color: scheme.onSurface,
                          ),
                        )
                      : const SizedBox(key: ValueKey('off')),
                ),
                // Con letra grande o pantalla estrecha se encoge, no se sale.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Una pantalla de Pisto en miniatura con los colores de [palette]: barra,
/// saldo, una tarjeta, dos filas y el botón de acción.
class _Mock extends StatelessWidget {
  const _Mock({required this.palette});
  final PistoPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    Widget bar(double width, Color color, {double height = 5}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height),
      ),
    );
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(22, p.textMuted, height: 4),
            const SizedBox(height: 6),
            bar(44, p.text, height: 8),
            const SizedBox(height: 8),
            // Una tarjeta en la superficie del tema, con el verde de ingreso.
            Container(
              height: 24,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: p.line),
              ),
              alignment: Alignment.centerLeft,
              child: bar(26, p.income, height: 5),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < 2; i++) ...[
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: p.surfaceMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(child: bar(double.infinity, p.line)),
                ],
              ),
              const SizedBox(height: 6),
            ],
            // Un enlace, en el color de texto de acción.
            bar(30, p.actionText, height: 4),
            const Spacer(),
            Center(
              child: Container(
                width: 24,
                height: 11,
                decoration: BoxDecoration(
                  color: p.action,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
