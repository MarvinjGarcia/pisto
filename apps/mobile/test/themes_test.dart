import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/season_calendar.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/theme/tokens.g.dart';
import 'package:money_manager/features/settings/theme_picker.dart';

PistoSeasonTokens _season(String id) =>
    PistoTokens.seasons.firstWhere((season) => season.id == id);

void main() {
  group('season calendar', () {
    test('Easter Sunday is computed for several years', () {
      expect(easterSunday(2024), DateTime(2024, 3, 31));
      expect(easterSunday(2025), DateTime(2025, 4, 20));
      expect(easterSunday(2026), DateTime(2026, 4, 5));
      expect(easterSunday(2027), DateTime(2027, 3, 28));
    });

    test('fixed seasons include both ends and may cross the year', () {
      final patrio = _season('patrio');
      expect(seasonIsActive(patrio, DateTime(2026, 9, 1)), isTrue);
      expect(seasonIsActive(patrio, DateTime(2026, 9, 30, 23, 59)), isTrue);
      expect(seasonIsActive(patrio, DateTime(2026, 10, 1)), isFalse);
      final navidad = _season('navidad');
      expect(seasonIsActive(navidad, DateTime(2026, 12, 1)), isTrue);
      expect(seasonIsActive(navidad, DateTime(2027, 1, 6)), isTrue);
      expect(seasonIsActive(navidad, DateTime(2027, 1, 7)), isFalse);
      expect(seasonIsActive(navidad, DateTime(2026, 11, 30)), isFalse);
    });

    test('Semana Santa follows Easter, two weeks before to one after', () {
      final verano = _season('verano');
      // Pascua 2026: 5 de abril.
      expect(seasonIsActive(verano, DateTime(2026, 3, 22)), isTrue);
      expect(seasonIsActive(verano, DateTime(2026, 3, 21)), isFalse);
      expect(seasonIsActive(verano, DateTime(2026, 4, 12)), isTrue);
      expect(seasonIsActive(verano, DateTime(2026, 4, 13)), isFalse);
    });

    test('an ordinary day has no season', () {
      expect(activeSeason(DateTime(2026, 11, 14)), isNull);
      expect(activeSeason(DateTime(2026, 12, 24))?.id, 'navidad');
    });
  });

  group('theme controller', () {
    test('an unknown saved theme falls back to the default one', () {
      final theme = ThemeController(palette: 'neón', persist: false);
      expect(theme.palette, PistoTokens.defaultTheme);
    });

    test('the palette is the theme plus the season accent on top', () {
      final grafito = PistoTokens.themes.firstWhere((t) => t.id == 'grafito');
      final navidad = _season('navidad');
      final theme = ThemeController(
        palette: 'grafito',
        persist: false,
        clock: () => DateTime(2026, 12, 20),
      );
      final light = theme.paletteFor(Brightness.light);
      expect(light.action, navidad.light.action);
      expect(light.actionText, navidad.light.actionText);
      // Lo demás es del tema: fondo, texto, ingreso.
      expect(light.bg, grafito.light.bg);
      expect(light.income, grafito.light.income);

      theme.setSeason(null);
      expect(theme.paletteFor(Brightness.light).action, grafito.light.action);
      expect(theme.season, isNull);
    });

    test('a season chosen by hand stays whatever the date', () {
      final theme = ThemeController(
        persist: false,
        clock: () => DateTime(2026, 11, 14),
      );
      expect(theme.seasonFollowsCalendar, isTrue);
      expect(theme.season, isNull);
      theme.setSeason('patrio');
      expect(theme.seasonFollowsCalendar, isFalse);
      expect(theme.season?.id, 'patrio');
      expect(
        theme.paletteFor(Brightness.dark).action,
        _season('patrio').dark.action,
      );
      // Volver al calendario: hoy no toca ninguna.
      theme.setSeasonFollowsCalendar(true);
      expect(theme.season, isNull);
    });

    test('leaving the calendar keeps the season being shown', () {
      final theme = ThemeController(
        persist: false,
        clock: () => DateTime(2026, 12, 24),
      );
      theme.setSeasonFollowsCalendar(false);
      expect(theme.seasonSetting, 'navidad');
      expect(theme.season?.id, 'navidad');
    });

    test('an unknown saved season falls back to the calendar', () {
      final theme = ThemeController(season: 'carnaval', persist: false);
      expect(theme.seasonFollowsCalendar, isTrue);
    });

    test('the app theme paints with the chosen palette', () {
      final bosque = PistoTokens.themes.firstWhere((t) => t.id == 'bosque');
      final data = pistoTheme(
        Brightness.dark,
        palette: bosque.dark,
        inverse: bosque.light,
      );
      expect(data.scaffoldBackgroundColor, bosque.dark.bg);
      expect(data.colorScheme.primary, bosque.dark.action);
      final colors = data.extension<PistoColors>()!;
      expect(colors.income, bosque.dark.income);
      // Lo «al revés» usa el mismo tema en el modo contrario.
      expect(colors.inverse.palette.bg, bosque.light.bg);
    });
  });

  testWidgets('choosing a theme in Apariencia changes the palette', (
    tester,
  ) async {
    final theme = ThemeController(
      persist: false,
      clock: () => DateTime(2026, 11, 14),
    );
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: AppearanceControls(theme: theme),
            ),
          ),
        ),
      ),
    );
    for (final name in ['Papel', 'Grafito', 'Bosque']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    await tester.tap(find.text('Bosque'));
    await tester.pumpAndSettle();
    expect(theme.palette, 'bosque');
    expect(
      find.text(
        PistoTokens.themes.firstWhere((t) => t.id == 'bosque').description,
      ),
      findsOneWidget,
    );
    // Elegir Septiembre patrio a mano, aunque hoy no toque.
    await tester.ensureVisible(find.text('Patrio'));
    await tester.tap(find.text('Patrio'));
    await tester.pumpAndSettle();
    expect(theme.season?.id, 'patrio');
    expect(theme.seasonFollowsCalendar, isFalse);
    expect(
      tester.widget<Switch>(find.byType(Switch)).value,
      isFalse,
      reason: 'elegir a mano apaga el calendario',
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(theme.seasonFollowsCalendar, isTrue);
    expect(theme.season, isNull);
  });
}
