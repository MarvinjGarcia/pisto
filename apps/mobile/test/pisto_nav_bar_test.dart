import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _items = [
  NavItem(
    label: 'Inicio',
    icon: LucideIcons.house,
    selectedIcon: LucideIcons.house,
  ),
  NavItem(
    label: 'Movimientos',
    icon: LucideIcons.arrowLeftRight,
    selectedIcon: LucideIcons.arrowLeftRight,
  ),
  NavItem(
    label: 'Estadísticas',
    icon: LucideIcons.chartColumn,
    selectedIcon: LucideIcons.chartColumn,
  ),
  NavItem(
    label: 'Más',
    icon: LucideIcons.layoutGrid,
    selectedIcon: LucideIcons.layoutGrid,
  ),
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
              onCreate: () {},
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

  group('integrated action', () {
    var taps = 0, creates = 0;
    Future<void> renderScaffold(WidgetTester tester, ThemeData theme) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      taps = creates = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                key: const ValueKey('under-the-fade'),
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(width: 120, height: 20),
              ),
            ),
            bottomNavigationBar: PistoNavBar(
              items: _items,
              index: 0,
              onCreate: () => creates++,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final brightness in Brightness.values) {
      testWidgets('five equal slots share a baseline in ${brightness.name}', (
        tester,
      ) async {
        await renderScaffold(tester, pistoTheme(brightness));
        final action = tester.getRect(find.byType(NewMovementButton));
        final bar = tester.getRect(find.byType(PistoNavBar));
        expect(action.size, const Size.square(newMovementButtonSize));
        expect(action.center.dx, closeTo(bar.center.dx, .5));
        expect(bar.contains(action.topLeft), true);
        expect(bar.contains(action.bottomRight), true);
        expect(find.byType(FloatingActionButton), findsNothing);
        final positions = [
          tester.getCenter(tab('Inicio')),
          tester.getCenter(tab('Movimientos')),
          action.center,
          tester.getCenter(tab('Estadísticas')),
          tester.getCenter(tab('Más')),
        ];
        for (final position in positions) {
          expect(position.dy, closeTo(action.center.dy, .5));
        }
        final spacing = positions[1].dx - positions[0].dx;
        for (var i = 2; i < positions.length; i++) {
          expect(positions[i].dx - positions[i - 1].dx, closeTo(spacing, .5));
        }
        await tester.tap(find.byTooltip('Registrar movimiento'));
        expect(creates, 1);
      });
    }

    testWidgets('the fade above the bar never swallows a tap', (tester) async {
      await renderScaffold(tester, pistoTheme(Brightness.light));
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
              onCreate: () {},
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // La isla es la única caja de la barra con sombra (en claro) o borde (en
    // oscuro).
    List<BoxShadow>? islandShadows(WidgetTester tester) {
      final island = find.descendant(
        of: find.byType(PistoNavBar),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              ((widget.decoration as BoxDecoration).border != null ||
                  (widget.decoration as BoxDecoration).boxShadow != null),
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
  });
}
