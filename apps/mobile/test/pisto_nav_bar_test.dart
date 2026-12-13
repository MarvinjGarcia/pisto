import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _items = [
  NavItem(
    label: 'Billetera',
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
  Finder label(String text) =>
      find.descendant(of: find.byType(PistoNavBar), matching: find.text(text));
  // Un solo punto que se desliza bajo la pestaña activa.
  Finder pill() => find.descendant(
    of: find.byType(PistoNavBar),
    matching: find.byType(AnimatedPositioned),
  );

  Future<void> render(
    WidgetTester tester, {
    bool reduceMotion = false,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var index = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(scale),
          ),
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

  testWidgets('only icons, each tab keeps its place; a dot slides', (
    tester,
  ) async {
    await render(tester);
    final ink = pistoTheme(Brightness.light).colorScheme.onSurface;
    for (final name in ['Billetera', 'Movimientos', 'Estadísticas', 'Más']) {
      // Sin texto a la vista; el nombre lo dicen el lector y el tooltip.
      expect(label(name), findsNothing, reason: name);
      expect(tab(name), findsOneWidget, reason: name);
      expect(find.bySemanticsLabel(name), findsOneWidget, reason: name);
    }
    final pillBox = tester.widget<DecoratedBox>(
      find.descendant(of: pill(), matching: find.byType(DecoratedBox)),
    );
    expect((pillBox.decoration as BoxDecoration).color, ink);
    final places = {
      for (final name in ['Billetera', 'Movimientos', 'Estadísticas', 'Más'])
        name: tester.getRect(tab(name)),
    };
    expect(
      tester.getCenter(pill()).dx,
      closeTo(places['Billetera']!.center.dx, .5),
    );
    // Al ir a otra, la píldora viaja hasta ella; nada más se mueve.
    await tester.tap(tab('Estadísticas'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final halfway = tester.getCenter(pill()).dx;
    await tester.pumpAndSettle();
    final there = places['Estadísticas']!.center.dx;
    expect(tester.getCenter(pill()).dx, closeTo(there, .5));
    expect(halfway, greaterThan(places['Billetera']!.center.dx));
    expect(halfway, lessThan(there - 1));
    for (final entry in places.entries) {
      expect(tester.getRect(tab(entry.key)), entry.value, reason: entry.key);
    }
  });

  testWidgets('with reduced animations the dot lands at once', (tester) async {
    await render(tester, reduceMotion: true);
    await tester.tap(tab('Más'));
    await tester.pump();
    final landed = tester.getCenter(pill()).dx;
    await tester.pumpAndSettle();
    expect(tester.getCenter(pill()).dx, closeTo(landed, 0.01));
    expect(landed, closeTo(tester.getCenter(tab('Más')).dx, .5));
  });

  testWidgets('with very large text nothing overflows', (tester) async {
    await render(tester, scale: 1.5);
    expect(tab('Billetera'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
      testWidgets(
        'a light bar with the + raised in the middle in ${brightness.name}',
        (tester) async {
          final theme = pistoTheme(brightness);
          await renderScaffold(tester, theme);
          final action = tester.getRect(find.byType(NewMovementButton));
          final bar = tester.getRect(find.byType(PistoNavBar));
          expect(action.size, const Size.square(newMovementButtonSize));
          expect(newMovementButtonSize, 52);
          // Dentro de la barra, para que el toque llegue aunque sobresalga.
          expect(bar.contains(action.topLeft), true);
          expect(bar.contains(action.bottomRight), true);
          expect(find.byType(FloatingActionButton), findsNothing);
          // La isla: 62 de alto, a 20 de los lados y 16 del borde de abajo.
          final island = tester.getRect(
            find.descendant(
              of: find.byType(PistoNavBar),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is DecoratedBox &&
                    widget.decoration is BoxDecoration &&
                    (widget.decoration as BoxDecoration).borderRadius ==
                        BorderRadius.circular(31),
              ),
            ),
          );
          expect(island.height, 62);
          expect(island.left, bar.left + 20);
          expect(island.right, bar.right - 20);
          expect(island.bottom, bar.bottom - 16);
          final islandBox = tester.widget<DecoratedBox>(
            find.descendant(
              of: find.byType(PistoNavBar),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is DecoratedBox &&
                    widget.decoration is BoxDecoration &&
                    (widget.decoration as BoxDecoration).borderRadius ==
                        BorderRadius.circular(31),
              ),
            ),
          );
          expect(
            (islandBox.decoration as BoxDecoration).color,
            brightness == Brightness.light
                ? theme.colorScheme.surfaceContainerLowest
                : theme.colorScheme.surfaceContainerHigh,
          );
          // El «+» sobresale por arriba de la barra.
          expect(action.top, lessThan(island.top));
          expect(action.center.dy, lessThan(island.center.dy));
          final positions = [
            tester.getRect(tab('Billetera')),
            tester.getRect(tab('Movimientos')),
            action,
            tester.getRect(tab('Estadísticas')),
            tester.getRect(tab('Más')),
          ];
          for (final position in [...positions.take(2), ...positions.skip(3)]) {
            expect(position.center.dy, closeTo(positions.first.center.dy, .5));
            expect(island.contains(position.center), true);
          }
          // De izquierda a derecha, de un extremo al otro de la isla, sin
          // montarse: el «+» va en medio de las cuatro pestañas.
          for (var i = 1; i < positions.length; i++) {
            expect(
              positions[i].left,
              greaterThanOrEqualTo(positions[i - 1].right - .01),
            );
          }
          expect(positions.first.left, closeTo(island.left + 9, .5));
          expect(positions.last.right, closeTo(island.right - 9, .5));
          // Los cinco lugares miden lo mismo: el «+» queda en el centro.
          expect(action.center.dx, closeTo(island.center.dx, .5));
          await tester.tap(find.byTooltip('Registrar movimiento'));
          expect(creates, 1);
        },
      );
    }

    testWidgets('the fade above the bar never swallows a tap', (tester) async {
      await renderScaffold(tester, pistoTheme(Brightness.light));
      await tester.tap(find.byKey(const ValueKey('under-the-fade')));
      expect(taps, 1);
    });
  });
  group('the shortcuts fan', () {
    late List<String> kinds;
    late int creates;

    Future<void> renderFan(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      kinds = [];
      creates = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(
            bottomNavigationBar: PistoNavBar(
              items: _items,
              index: 0,
              onCreate: () => creates++,
              onCreateKind: kinds.add,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (kind, label) in [
      ('expense', 'Gasto'),
      ('transfer', 'Transferir'),
      ('income', 'Ingreso'),
    ]) {
      testWidgets('the «+» opens three shortcuts; $label creates a $kind', (
        tester,
      ) async {
        await renderFan(tester);
        expect(find.byKey(newMovementShortcutKey(kind)), findsNothing);
        await tester.tap(find.byTooltip('Registrar movimiento'));
        await tester.pumpAndSettle();
        // Abierto, el «+» es una «×» para cerrar.
        expect(find.byTooltip('Cerrar'), findsOneWidget);
        for (final other in ['expense', 'transfer', 'income']) {
          expect(find.byKey(newMovementShortcutKey(other)), findsOneWidget);
        }
        expect(find.text(label), findsOneWidget);
        // En abanico, por encima del botón.
        final plus = tester.getCenter(find.byType(NewMovementButton));
        expect(
          tester.getCenter(find.byKey(newMovementShortcutKey(kind))).dy,
          lessThan(plus.dy - 40),
        );
        await tester.tap(find.byKey(newMovementShortcutKey(kind)));
        await tester.pumpAndSettle();
        expect(kinds, [kind]);
        expect(creates, 0);
        expect(find.byKey(newMovementShortcutKey(kind)), findsNothing);
        expect(find.byTooltip('Registrar movimiento'), findsOneWidget);
      });
    }

    testWidgets('the «×» or a tap outside closes it without creating', (
      tester,
    ) async {
      await renderFan(tester);
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byKey(newMovementShortcutKey('expense')), findsNothing);
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 200));
      await tester.pumpAndSettle();
      expect(find.byKey(newMovementShortcutKey('expense')), findsNothing);
      expect(kinds, isEmpty);
      expect(creates, 0);
    });
  });

  for (final play in [false, true]) {
    testWidgets('the waiting note sits above the raised + (play: $play)', (
      tester,
    ) async {
      // Más ancha que un teléfono: en las pruebas cada letra mide lo que un
      // cuadrado y el aviso con «Jugar» no cabría en 390.
      tester.view.physicalSize = const Size(520, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(
            bottomNavigationBar: PistoNavBar(
              items: _items,
              index: 0,
              onCreate: () {},
              onSelected: (_) {},
              waiting: true,
              onPlay: play ? () {} : null,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final note = tester.getRect(
        find
            .ancestor(
              of: find.text('Despertando el servidor…'),
              matching: find.byType(Material),
            )
            .first,
      );
      final action = tester.getRect(find.byType(NewMovementButton));
      // Ni el aviso pisa el «+», ni el «+» (con su aro de 5) el aviso.
      expect(note.bottom, lessThanOrEqualTo(action.top - 5));
      expect(tester.takeException(), isNull);
    });
  }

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

    // La barra: la caja redondeada de 31.
    List<BoxShadow>? islandShadows(WidgetTester tester) {
      final island = find.descendant(
        of: find.byType(PistoNavBar),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).borderRadius ==
                  BorderRadius.circular(31),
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
