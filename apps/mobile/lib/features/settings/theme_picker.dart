import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/season_calendar.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/pill_segments.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/whole_words.dart';
import 'group_title.dart';
import '../../core/widgets/pressable.dart';

/// Los colores de la app: el tema con su modo, y la temporada.
class AppearanceControls extends StatelessWidget {
  const AppearanceControls({super.key, required this.theme});
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const GroupTitle('Tema'),
      PalettePicker(theme: theme),
      const SizedBox(height: 14),
      ThemePicker(theme: theme),
      const SizedBox(height: 26),
      const GroupTitle('Temporada'),
      SeasonPicker(theme: theme),
    ],
  );
}

/// El tema de color (Papel, Grafito, Bosque…) como pantallitas de Pisto: cada una
/// con los colores que tendría la app al elegirla, en el modo que se está viendo y
/// con la temporada puesta.
class PalettePicker extends StatelessWidget {
  const PalettePicker({super.key, required this.theme});
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: theme,
    builder: (context, _) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final season = theme.season;
      PistoPalette dressed(PistoPalette base) => season == null
          ? base
          : (dark ? season.dark : season.light).apply(base);
      return Row(
        children: [
          for (final (index, option) in PistoTokens.themes.indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(
              child: _ThemeOption(
                option: option,
                palette: dressed(dark ? option.dark : option.light),
                selected: option.id == theme.palette,
                onTap: () {
                  if (option.id == theme.palette) return;
                  Haptics.selection();
                  theme.setPalette(option.id);
                },
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// El modo: el del teléfono, claro u oscuro.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key, required this.theme});
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: theme,
    builder: (context, _) => PillSegments<ThemeMode>(
      label: 'Modo',
      selected: theme.mode,
      segments: const [
        PillSegment(ThemeMode.system, 'Sistema', semanticLabel: 'Modo Sistema'),
        PillSegment(ThemeMode.light, 'Claro', semanticLabel: 'Modo Claro'),
        PillSegment(ThemeMode.dark, 'Oscuro', semanticLabel: 'Modo Oscuro'),
      ],
      onSelected: (mode) {
        if (theme.mode == mode) return;
        Haptics.selection();
        theme.setMode(mode);
      },
    ),
  );
}

/// La temporada como fichas con su símbolo, en su color, y su nombre. Arriba, a lo
/// ancho, «Automática»: la pone sola en su fecha y lleva el color de la que toca
/// hoy. Las demás se quedan puestas sea la fecha que sea.
class SeasonPicker extends StatelessWidget {
  const SeasonPicker({super.key, required this.theme});
  final ThemeController theme;

  /// El nombre corto para la ficha; el completo se lee en voz alta.
  static String _short(PistoSeasonTokens season) => switch (season.id) {
    'patrio' => 'Patrio',
    'verano' => 'Verano',
    _ => season.name,
  };

  static IconData _icon(String id) => switch (id) {
    'patrio' => LucideIcons.flag,
    'navidad' => LucideIcons.treePine,
    'verano' => LucideIcons.sun,
    _ => LucideIcons.partyPopper,
  };

  /// Qué hace «Automática»: si está puesta, qué toca hoy y hasta cuándo.
  String get _today {
    if (!theme.seasonFollowsCalendar) return 'Cada una en su fecha';
    final today = theme.seasonToday;
    return today == null
        ? 'Hoy no toca ninguna'
        : 'Hoy: ${today.name}, hasta el '
              '${dayAndMonth(seasonEnds(today, theme.today))}';
  }

  /// Lo que no se ve en las fichas; en Android, también lo del icono del launcher,
  /// que sigue a la temporada (core/brand/app_icon.dart).
  String _note(TargetPlatform platform) => [
    if (!theme.seasonFollowsCalendar)
      theme.season == null
          ? 'No se pondrá ninguna, ni siquiera en su fecha.'
          : 'Se queda puesta todo el año.',
    if (platform == TargetPlatform.android)
      'El icono de Pisto también cambia, al rato de salir.',
  ].join(' ');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: theme,
    builder: (context, _) {
      final data = Theme.of(context);
      final dark = data.brightness == Brightness.dark;
      final base = dark ? theme.theme.dark : theme.theme.light;
      PistoPalette colors(PistoSeasonTokens season) =>
          (dark ? season.dark : season.light).apply(base);
      final auto = theme.seasonFollowsCalendar;
      final shown = theme.season?.id;
      final today = theme.seasonToday;
      final note = _note(data.platform);
      _SeasonTile tile({
        required String label,
        required String semantics,
        required IconData icon,
        required PistoPalette? palette,
        required bool selected,
        required VoidCallback choose,
        String? detail,
      }) => _SeasonTile(
        label: label,
        semantics: semantics,
        icon: icon,
        color: palette?.action ?? base.line,
        onColor: palette?.onAction ?? base.text,
        selected: selected,
        detail: detail,
        onTap: () {
          if (selected) return;
          Haptics.selection();
          choose();
        },
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tile(
            label: 'Automática',
            semantics: 'Temporada automática',
            detail: _today,
            icon: LucideIcons.calendarDays,
            palette: today == null ? null : colors(today),
            selected: auto,
            choose: () => theme.setSeasonFollowsCalendar(true),
          ),
          const SizedBox(height: _gap),
          LayoutBuilder(
            builder: (context, box) {
              // Con letra grande, una por fila: los nombres se leen.
              final width = largeText(context)
                  ? box.maxWidth
                  : (box.maxWidth - _gap) / 2;
              return Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (final option in [
                    for (final season in PistoTokens.seasons)
                      tile(
                        label: _short(season),
                        semantics: 'Temporada ${season.name}',
                        icon: _icon(season.id),
                        palette: colors(season),
                        selected: !auto && shown == season.id,
                        choose: () => theme.setSeason(season.id),
                      ),
                    tile(
                      label: 'Ninguna',
                      semantics: 'Sin temporada',
                      icon: LucideIcons.ban,
                      palette: null,
                      selected: !auto && shown == null,
                      choose: () => theme.setSeason(null),
                    ),
                  ])
                    SizedBox(width: width, child: option),
                ],
              );
            },
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              note,
              style: data.textTheme.bodySmall?.copyWith(
                color: data.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    },
  );

  static const _gap = 8.0;
}

/// Una ficha de temporada: su símbolo en su color y su nombre. La elegida lleva un
/// borde de tinta, como las mascotas.
class _SeasonTile extends StatelessWidget {
  const _SeasonTile({
    required this.label,
    required this.semantics,
    required this.icon,
    required this.color,
    required this.onColor,
    required this.selected,
    required this.onTap,
    this.detail,
  });
  final String label, semantics;
  final String? detail;
  final IconData icon;
  final Color color, onColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      value: detail,
      excludeSemantics: true,
      onTap: onTap,
      child: Sinks(
        child: Material(
          color: cardColor(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected ? scheme.onSurface : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, size: 18, color: onColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        WholeWords(
                          label,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                        if (detail case final detail?)
                          Text(
                            detail,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El nombre de una opción: con letra grande o pantalla estrecha se encoge, no se
/// corta ni se sale.
class _Name extends StatelessWidget {
  const _Name(this.text, {required this.selected});
  final String text;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    // El mismo alto para todos, se encoja o no: así quedan en línea.
    height: MediaQuery.textScalerOf(context).scale(20),
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
    ),
  );
}

/// Un tema: su pantallita con el nombre debajo. La elegida lleva un aro de tinta.
class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.option,
    required this.palette,
    required this.selected,
    required this.onTap,
  });
  final PistoThemeTokens option;
  final PistoPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: 'Tema ${option.name}',
    // Quien no ve la pantallita oye cómo es.
    hint: option.description,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: motionDuration(context, PistoMotion.standard),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected
                    ? Theme.of(context).colorScheme.onSurface
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: MiniScreen(palette: palette),
          ),
          const SizedBox(height: 6),
          _Name(option.name, selected: selected),
        ],
      ),
    ),
  );
}

/// Pisto en miniatura con los colores de [palette]: el saldo, un movimiento y la
/// barra con el «+». Son formas, sin texto: se entiende igual con letra grande.
class MiniScreen extends StatelessWidget {
  const MiniScreen({super.key, required this.palette});
  final PistoPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    Widget bar(Color color, double part, double height) => FractionallySizedBox(
      widthFactor: part,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );
    Widget dot(Color color, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return Container(
      height: 136,
      padding: const EdgeInsets.fromLTRB(9, 11, 9, 8),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bar(p.text, .5, 6),
          const SizedBox(height: 9),
          Container(
            padding: const EdgeInsets.fromLTRB(8, 9, 8, 9),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: p.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                bar(p.text, .8, 7),
                const SizedBox(height: 6),
                bar(p.income, .5, 5),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              dot(p.surfaceMuted, 12),
              const SizedBox(width: 6),
              Expanded(child: bar(p.textMuted, .75, 5)),
            ],
          ),
          const Spacer(),
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                dot(p.textMuted, 6),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: p.action,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(LucideIcons.plus, size: 12, color: p.onAction),
                ),
                dot(p.textMuted, 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
