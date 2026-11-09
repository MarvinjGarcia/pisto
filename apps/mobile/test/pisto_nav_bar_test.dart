import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';

const _items = [
  NavItem(label: 'Inicio', icon: Icons.home_outlined, selectedIcon: Icons.home),
  NavItem(
    label: 'Movimientos',
    icon: Icons.receipt_long_outlined,
    selectedIcon: Icons.receipt_long,
  ),
  NavItem(
    label: 'Estadísticas',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart,
  ),
  NavItem(label: 'Más', icon: Icons.more_horiz, selectedIcon: Icons.more_horiz),
];

void main() {
  late List<Object?> haptics;
  late List<int> selected;

  setUp(() {
    haptics = [];
    selected = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Finder tab(String label) => find.descendant(
    of: find.byType(PistoNavBar),
    matching: find.byTooltip(label),
  );
  // La píldora de tinta es lo único que dibuja el indicador de la pestaña activa.
  final pill = find.descendant(
    of: find.byType(PistoNavBar),
    matching: find.byType(AnimatedPositioned),
  );

  Future<void> render(WidgetTester tester, {bool reduceMotion = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var index = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: StatefulBuilder(
            builder: (context, setState) => PistoNavBar(
              items: _items,
              index: index,
              gap: true,
              onSelected: (i) {
                selected.add(i);
                setState(() => index = i);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the ink pill sits under the active tab and glides to the next', (
    tester,
  ) async {
    await render(tester);
    final home = tester.getCenter(tab('Inicio'));
    expect(tester.getCenter(pill).dx, closeTo(home.dx, 0.5));

    await tester.tap(tab('Estadísticas'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final halfway = tester.getCenter(pill).dx;
    await tester.pumpAndSettle();
    final stats = tester.getCenter(tab('Estadísticas'));

    expect(tester.getCenter(pill).dx, closeTo(stats.dx, 0.5));
    // A mitad de camino todavía no llegó: se desliza, no salta.
    expect(halfway, greaterThan(home.dx));
    expect(halfway, lessThan(stats.dx - 1));
  });

  testWidgets('with reduced animations the pill lands at once', (tester) async {
    await render(tester, reduceMotion: true);
    await tester.tap(tab('Más'));
    await tester.pump();
    final landed = tester.getCenter(pill).dx;
    await tester.pumpAndSettle();
    expect(tester.getCenter(pill).dx, closeTo(landed, 0.01));
    expect(landed, closeTo(tester.getCenter(tab('Más')).dx, 0.5));
  });

  testWidgets('changing tab vibrates once; tapping the active one does not', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(tab('Movimientos'));
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    await tester.tap(tab('Movimientos'));
    await tester.pumpAndSettle();
    expect(haptics, hasLength(1));
    // El toque sobre la pestaña activa sigue llegando (refresca esa pestaña).
    expect(selected, [1, 1]);
  });

  group('with the + button and a scrolling body', () {
    var taps = 0;
    Future<void> renderScaffold(WidgetTester tester, ThemeData theme) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            // Un objetivo pegado al borde inferior del cuerpo, dentro de la zona
            // que cubre el desvanecido.
            body: Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                key: const ValueKey('under-the-fade'),
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(width: 120, height: 20),
              ),
            ),
            floatingActionButtonLocation: const LoweredCenterDocked(),
            floatingActionButton: NewMovementButton(onPressed: () {}),
            bottomNavigationBar: PistoNavBar(
              items: _items,
              index: 0,
              gap: true,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final brightness in Brightness.values) {
      testWidgets(
        'the + button stands 10 px proud, ringed in paper (${brightness.name})',
        (tester) async {
          final theme = pistoTheme(brightness);
          await renderScaffold(tester, theme);
          final button = find.byType(FloatingActionButton);
          final fab = tester.getRect(button);
          final bar = tester.getRect(find.byType(PistoNavBar));
          expect(
            fab.size,
            const Size(newMovementButtonSize, newMovementButtonSize),
          );
          // La isla empieza 16 px bajo el borde de la barra; el botón sobresale 10.
          expect(fab.top, closeTo(bar.top + 16 - 10, 0.5));
          expect(fab.center.dx, closeTo(bar.center.dx, 0.5));

          final ring = find.ancestor(
            of: button,
            matching: find.byType(DecoratedBox),
          );
          final decoration =
              tester.widget<DecoratedBox>(ring.first).decoration
                  as BoxDecoration;
          expect(decoration.color, theme.scaffoldBackgroundColor);
          expect(
            tester.getSize(ring.first),
            const Size(newMovementButtonSize + 10, newMovementButtonSize + 10),
          );
        },
      );
    }

    testWidgets('the fade above the bar never swallows a tap', (tester) async {
      await renderScaffold(tester, pistoTheme(Brightness.light));
      final target = tester.getRect(
        find.byKey(const ValueKey('under-the-fade')),
      );
      // El objetivo queda justo sobre la barra, bajo el degradado.
      expect(
        target.bottom,
        closeTo(tester.getRect(find.byType(PistoNavBar)).top, 0.5),
      );
      await tester.tap(find.byKey(const ValueKey('under-the-fade')));
      expect(taps, 1);
    });
  });

  group('shadows', () {
    Future<void> renderIn(WidgetTester tester, Brightness brightness) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(brightness),
          home: Scaffold(
            bottomNavigationBar: PistoNavBar(
              items: _items,
              index: 0,
              gap: true,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // La isla es la única caja de la barra con borde en los cuatro lados.
    List<BoxShadow>? islandShadows(WidgetTester tester) {
      final island = find.descendant(
        of: find.byType(PistoNavBar),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).border != null,
        ),
      );
      return (tester.widget<DecoratedBox>(island).decoration as BoxDecoration)
          .boxShadow;
    }

    testWidgets('in light the island floats on an ink-tinted shadow', (
      tester,
    ) async {
      await renderIn(tester, Brightness.light);
      expect(islandShadows(tester), isNotEmpty);
    });

    testWidgets('in dark the island casts no shadow', (tester) async {
      // Sobre un fondo casi negro una sombra negra solo se ve como una mancha
      // bajo la barra: la isla se separa por su fondo y su borde.
      await renderIn(tester, Brightness.dark);
      expect(islandShadows(tester) ?? const <BoxShadow>[], isEmpty);
    });

    test('in dark the + button casts no shadow either, in light it does', () {
      final dark = pistoTheme(Brightness.dark).floatingActionButtonTheme;
      final light = pistoTheme(Brightness.light).floatingActionButtonTheme;
      expect(dark.elevation, 0);
      expect(dark.highlightElevation, 0);
      expect(light.elevation, greaterThan(0));
    });
  });
}
