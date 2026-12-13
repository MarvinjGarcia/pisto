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
  // Cada pestaña lleva su propia píldora (un AnimatedContainer) que se abre al
  // volverse la activa.
  Finder pill(String label) =>
      find.descendant(of: tab(label), matching: find.byType(AnimatedContainer));
  Color? pillColor(WidgetTester tester, String label) =>
      (tester.widget<AnimatedContainer>(pill(label)).decoration
              as BoxDecoration)
          .color;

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

  testWidgets('the active tab is a paper pill with its name; the rest, icons', (
    tester,
  ) async {
    await render(tester);
    final paper = pistoTheme(Brightness.light).colorScheme.surface;
    expect(label('Billetera'), findsOneWidget);
    final name = tester.widget<Text>(label('Billetera'));
    expect(name.style?.fontSize, 13);
    expect(name.style?.fontWeight, FontWeight.w800);
    expect(pillColor(tester, 'Billetera'), paper);
    // Las apagadas: solo el icono, en un círculo de 44 sin relleno.
    for (final other in ['Movimientos', 'Estadísticas', 'Más']) {
      expect(label(other), findsNothing, reason: other);
      expect(tester.getSize(tab(other)), const Size.square(44), reason: other);
      expect(pillColor(tester, other)?.a, 0, reason: other);
    }
    final home = tester.getSize(tab('Billetera'));
    expect(home.height, 44);
    expect(home.width, greaterThan(44));
    // Al ir a otra, la píldora se abre ahí (con su nombre al lado del icono) y
    // se recoge en la anterior.
    await tester.tap(tab('Estadísticas'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final halfway = tester.getSize(tab('Estadísticas')).width;
    await tester.pumpAndSettle();
    final stats = tester.getSize(tab('Estadísticas')).width;
    expect(label('Estadísticas'), findsOneWidget);
    expect(label('Billetera'), findsNothing);
    expect(tester.getSize(tab('Billetera')), const Size.square(44));
    expect(pillColor(tester, 'Estadísticas'), paper);
    expect(
      tester.getCenter(label('Estadísticas')).dy,
      closeTo(tester.getCenter(tab('Estadísticas')).dy, 1),
    );
    // A mitad de camino todavía no llegó: crece, no salta.
    expect(halfway, greaterThan(44));
    expect(halfway, lessThan(stats - 1));
  });

  testWidgets('with reduced animations the pill lands at once', (tester) async {
    await render(tester, reduceMotion: true);
    await tester.tap(tab('Más'));
    await tester.pump();
    final landed = tester.getSize(tab('Más')).width;
    await tester.pumpAndSettle();
    expect(tester.getSize(tab('Más')).width, closeTo(landed, 0.01));
    expect(landed, greaterThan(44));
  });

  testWidgets('with very large text the active tab keeps only its icon', (
    tester,
  ) async {
    await render(tester, scale: 1.5);
    expect(label('Billetera'), findsNothing);
    expect(tester.getSize(tab('Billetera')), const Size.square(44));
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
        'an ink island whose slots share a baseline in ${brightness.name}',
        (tester) async {
          await renderScaffold(tester, pistoTheme(brightness));
          final action = tester.getRect(find.byType(NewMovementButton));
          final bar = tester.getRect(find.byType(PistoNavBar));
          expect(action.size, const Size.square(newMovementButtonSize));
          expect(newMovementButtonSize, 52);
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
          final positions = [
            tester.getRect(tab('Billetera')),
            tester.getRect(tab('Movimientos')),
            action,
            tester.getRect(tab('Estadísticas')),
            tester.getRect(tab('Más')),
          ];
          for (final position in positions) {
            expect(position.center.dy, closeTo(action.center.dy, .5));
            expect(island.contains(position.center), true);
          }
          // De izquierda a derecha, de un extremo al otro de la isla, sin
          // montarse: el «+» va en medio de las cuatro pestañas.
          for (var i = 1; i < positions.length; i++) {
            expect(positions[i].left, greaterThan(positions[i - 1].right));
          }
          expect(positions.first.left, closeTo(island.left + 9, .5));
          expect(positions.last.right, closeTo(island.right - 9, .5));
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
