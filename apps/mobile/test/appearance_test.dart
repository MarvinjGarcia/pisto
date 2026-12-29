import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/season_calendar.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/theme/tokens.g.dart';
import 'package:money_manager/features/settings/appearance_screen.dart';
import 'package:money_manager/features/settings/mascot_picker.dart';
import 'package:money_manager/features/settings/theme_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'more_screen_test.dart' show loadFonts;

void main() {
  late ThemeController theme;
  late MascotStore mascots;
  setUpAll(loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    theme = ThemeController(
      initial: ThemeMode.light,
      persist: false,
      clock: () => DateTime(2026, 12, 28),
    );
    mascots = MascotStore();
  });
  tearDown(() {
    theme.dispose();
    mascots.dispose();
  });

  // Como en la app: el tema se reconstruye con lo elegido.
  Future<void> render(
    WidgetTester tester, {
    Size size = const Size(390, 1100),
    double scale = 1,
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ThemeData data(Brightness brightness) => pistoTheme(
      brightness,
      palette: theme.paletteFor(brightness),
      inverse: theme.inverseFor(brightness),
      season: theme.season?.id,
    ).copyWith(platform: platform);
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: theme,
        builder: (context, _) => MaterialApp(
          theme: data(Brightness.light),
          darkTheme: data(Brightness.dark),
          themeMode: theme.mode,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: AppearanceScreen(theme: theme, mascots: mascots),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Christmas is a pine tree, not a star', (tester) async {
    await render(tester);
    expect(find.byIcon(LucideIcons.treePine), findsOneWidget);
    expect(find.byIcon(LucideIcons.star), findsNothing);
  });

  PistoPalette mini(WidgetTester tester, String name) => tester
      .widget<MiniScreen>(
        find.descendant(
          of: find.ancestor(
            of: find.text(name),
            matching: find.byType(GestureDetector),
          ),
          matching: find.byType(MiniScreen),
        ),
      )
      .palette;

  testWidgets('each theme is a small screen in the colors it would have', (
    tester,
  ) async {
    await render(tester);
    final themes = PistoTokens.themes;
    final navidad = PistoTokens.seasons.firstWhere((s) => s.id == 'navidad');
    expect(find.byType(MiniScreen), findsNWidgets(themes.length));
    for (final option in themes) {
      final shown = mini(tester, option.name);
      expect(shown.bg, option.light.bg, reason: option.name);
      expect(shown.action, navidad.light.action, reason: option.name);
    }
    // En oscuro y sin temporada, las tres cambian con lo elegido.
    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ninguna').first);
    await tester.pumpAndSettle();
    expect(theme.seasonSetting, 'none');
    for (final option in themes) {
      final shown = mini(tester, option.name);
      expect(shown.bg, option.dark.bg, reason: option.name);
      expect(shown.action, option.dark.action, reason: option.name);
    }
    await tester.tap(find.text('Bosque'));
    await tester.pumpAndSettle();
    expect(theme.palette, 'bosque');
  });

  testWidgets('everything is in sight, with nothing to unfold', (tester) async {
    await render(tester, size: const Size(390, 844));
    expect(find.byType(ExpansionTile), findsNothing);
    for (final name in ['Papel', 'Sistema', 'Automática', 'Verano', 'Bony']) {
      expect(find.text(name).hitTestable(), findsOneWidget, reason: name);
    }
    await tester.tap(find.byKey(mascotOptionKey(MascotKind.guara)));
    await tester.pumpAndSettle();
    expect(mascots.kind, MascotKind.guara);
  });

  testWidgets('Automática says what is on today and until when', (
    tester,
  ) async {
    await render(tester);
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Hoy: Navidad, hasta el 6 de enero'), findsOneWidget);
    await tester.tap(find.text('Verano'));
    await tester.pumpAndSettle();
    expect(theme.seasonSetting, 'verano');
    expect(find.textContaining('Se queda puesta todo el año.'), findsOneWidget);
    expect(find.text('Cada una en su fecha'), findsOneWidget);
    await tester.tap(find.text('Automática'));
    await tester.pumpAndSettle();
    expect(theme.seasonSetting, ThemeController.seasonAuto);
    expect(theme.season?.id, 'navidad');
  });

  test('the last day of each season', () {
    PistoSeasonTokens season(String id) =>
        PistoTokens.seasons.firstWhere((s) => s.id == id);
    for (final (id, now) in [
      ('navidad', DateTime(2026, 12, 28)),
      ('navidad', DateTime(2027, 1, 3)),
      ('patrio', DateTime(2026, 9, 1)),
      ('verano', easterSunday(2027)),
    ]) {
      final end = seasonEnds(season(id), now);
      expect(seasonIsActive(season(id), end), isTrue, reason: '$id $now');
      expect(
        seasonIsActive(season(id), DateTime(end.year, end.month, end.day + 1)),
        isFalse,
        reason: '$id $now',
      );
      expect(end.isBefore(now), isFalse);
    }
    expect(
      dayAndMonth(seasonEnds(season('navidad'), DateTime(2026, 12, 28))),
      '6 de enero',
    );
  });

  testWidgets('everything can be chosen with a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await render(tester);
    for (final (label, done) in [
      ('Tema Grafito', () => theme.palette == 'grafito'),
      ('Modo Oscuro', () => theme.mode == ThemeMode.dark),
      ('Sin temporada', () => theme.seasonSetting == 'none'),
      ('Temporada automática', () => theme.seasonFollowsCalendar),
      ('Mascota Guara', () => mascots.kind == MascotKind.guara),
    ]) {
      expect(done(), isFalse, reason: label);
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      expect(
        node,
        isSemantics(isButton: true, hasTapAction: true, isSelected: false),
        reason: label,
      );
      tester.semantics.tap(find.semantics.byLabel(label));
      await tester.pumpAndSettle();
      expect(done(), isTrue, reason: label);
    }
    semantics.dispose();
  });

  testWidgets('it is said once that it stays on this phone', (tester) async {
    await render(tester);
    expect(find.textContaining('Se guarda'), findsOneWidget);
    expect(find.textContaining('El icono de Pisto'), findsOneWidget);
    // En iPhone el icono no cambia: no se promete.
    await render(tester, platform: TargetPlatform.iOS);
    expect(find.textContaining('El icono de Pisto'), findsNothing);
  });

  testWidgets('at 200 % on a narrow phone every name is whole', (tester) async {
    await render(tester, size: const Size(320, 2400), scale: 2);
    expect(tester.takeException(), isNull);
    for (final name in ['Grafito', 'Sistema', 'Navidad', 'Barrito']) {
      final rect = tester.getRect(find.text(name).first);
      expect(rect.left, greaterThanOrEqualTo(0), reason: name);
      expect(rect.right, lessThanOrEqualTo(320), reason: name);
    }
    // Una temporada por fila, para que el nombre se lea.
    double top(String name) => tester.getTopLeft(find.text(name).first).dy;
    expect(top('Navidad'), greaterThan(top('Patrio') + 40));
    expect(top('Verano'), greaterThan(top('Navidad') + 40));
  });
}
