// Lo que se rehace al usar la app. Desplazar, cambiar de pestaña y teclear el
// importe pasan muchas veces por minuto: si cada vez se reconstruyen pantallas
// enteras, se nota como tirones. Aquí se cuenta qué se rehace y se comprueba
// que lo que debe seguir al día, lo sigue.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/motion/page_transitions.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/core/widgets/title_bar.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

import 'amount_helpers.dart';
import 'movements_test.dart' show FakeMovements, space;
import 'quick_add_test.dart' show QuickFinance;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth, FakeFinance;

/// Cuántas veces se reconstruye cada tipo de widget mientras corre [run].
Future<Map<String, int>> buildsDuring(Future<void> Function() run) async {
  final builds = <String, int>{};
  final before = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, _) {
    final name = element.widget.runtimeType.toString();
    builds[name] = (builds[name] ?? 0) + 1;
  };
  try {
    await run();
  } finally {
    debugOnRebuildDirtyWidget = before;
  }
  return builds;
}

/// Una pestaña de mentira que cuenta cuándo nace y cuándo se dibuja.
class _Page extends StatefulWidget {
  const _Page(this.name, this.version, {super.key});
  final String name;
  final int version;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  static final born = <String, int>{}, drawn = <String, int>{};

  @override
  void initState() {
    super.initState();
    born[widget.name] = (born[widget.name] ?? 0) + 1;
  }

  @override
  Widget build(BuildContext context) {
    drawn[widget.name] = (drawn[widget.name] ?? 0) + 1;
    return Text('${widget.name} v${widget.version}');
  }
}

void main() {
  group('TabSwitcher', () {
    setUp(() {
      _PageState.born.clear();
      _PageState.drawn.clear();
    });

    Widget tabs(
      String current,
      int version, {
      Set<String> opened = const {'a', 'b'},
      int serial = 0,
    }) => MaterialApp(
      home: TabSwitcher<String>(
        current: current,
        order: const ['a', 'b'],
        pages: {
          for (final tab in ['a', 'b'])
            if (opened.contains(tab))
              tab: _Page(tab, version, key: ValueKey('$tab:$serial')),
        },
      ),
    );
    Finder shown(String text) => find.text(text, skipOffstage: false);
    int drawn(String tab) => _PageState.drawn[tab] ?? 0;
    int born(String tab) => _PageState.born[tab] ?? 0;

    testWidgets('a hidden tab is left as it was until it shows again', (
      tester,
    ) async {
      await tester.pumpWidget(tabs('a', 1));
      expect((drawn('a'), drawn('b')), (1, 1));
      // Algo cambia fuera: la que se ve se pone al día; la oculta, no.
      await tester.pumpWidget(tabs('a', 2));
      await tester.pumpWidget(tabs('a', 3));
      expect(find.text('a v3'), findsOneWidget);
      expect(drawn('b'), 1);
      expect(shown('b v1'), findsOneWidget);
      // Al elegirla llega con lo último, sin haber perdido su estado.
      await tester.pumpWidget(tabs('b', 4));
      expect(find.text('b v4'), findsOneWidget);
      expect(born('b'), 1);
      await tester.pumpAndSettle();
      // Y ahora la que descansa es la otra.
      final before = drawn('a');
      await tester.pumpWidget(tabs('b', 5));
      expect(find.text('b v5'), findsOneWidget);
      expect(drawn('a'), before);
      expect(shown('a v4'), findsOneWidget);
    });

    testWidgets('the tab that leaves stays up to date while it is seen', (
      tester,
    ) async {
      await tester.pumpWidget(tabs('a', 1));
      await tester.pumpWidget(tabs('b', 2));
      // A mitad del cambio se ven las dos: las dos siguen lo que pase.
      await tester.pump(TabSwitcher.duration ~/ 2);
      await tester.pumpWidget(tabs('b', 3));
      expect(find.text('a v3'), findsOneWidget);
      expect(find.text('b v3'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('a hidden tab with another key is a new screen at once', (
      tester,
    ) async {
      await tester.pumpWidget(tabs('a', 1));
      // Otra clave es otra pantalla (otro espacio, otro filtro): no se guarda
      // la vieja hasta que se mire.
      await tester.pumpWidget(tabs('a', 2, serial: 1));
      expect(born('b'), 2);
      expect(shown('b v2'), findsOneWidget);
      expect(shown('b v1'), findsNothing);
    });

    testWidgets('a tab that was closed starts over when it opens again', (
      tester,
    ) async {
      await tester.pumpWidget(tabs('a', 1));
      await tester.pumpWidget(tabs('a', 2, opened: {'a'}));
      expect(shown('b v1'), findsNothing);
      await tester.pumpWidget(tabs('a', 3));
      expect(born('b'), 2);
      expect(shown('b v3'), findsOneWidget);
    });
  });

  group('the tabs of the app', () {
    late FakeAuth auth;
    late SessionController session;
    late ThemeController theme;

    Future<void> render(WidgetTester tester, {Size? size}) async {
      if (size != null) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
          movements: FakeMovements(),
          statistics: FakeStatistics(),
        ),
      );
      await tester.pumpAndSettle();
    }

    tearDown(() async {
      session.dispose();
      theme.dispose();
      await auth.events.close();
    });

    Finder tab(String label) => find.descendant(
      of: find.byType(PistoNavBar),
      matching: find.byTooltip(label),
    );
    Future<void> go(WidgetTester tester, String label) async {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
    }

    const screens = [
      'HomeScreen',
      'MovementsScreen',
      'StatisticsScreen',
      'MoreScreen',
    ];

    testWidgets('scrolling moves the two bars and rebuilds no screen', (
      tester,
    ) async {
      await render(tester, size: const Size(390, 600));
      await go(tester, 'Más');
      final list = find.byType(Scrollable).hitTestable().first;
      bool compact() =>
          tester.widget<PistoNavBar>(find.byType(PistoNavBar)).compact;
      bool edge() =>
          tester.widget<TitleBarEdge>(find.byType(TitleBarEdge)).visible;
      expect((compact(), edge()), (false, false));

      final down = await buildsDuring(() async {
        await tester.drag(list, const Offset(0, -160));
        await tester.pumpAndSettle();
      });
      // Las dos barras se enteran…
      expect((compact(), edge()), (true, true));
      // …sin rehacer la app ni ninguna pestaña, se vea o no.
      expect(down['WorkspaceShell'], isNull);
      for (final screen in screens) {
        expect(down[screen], isNull, reason: screen);
      }

      final up = await buildsDuring(() async {
        await tester.drag(list, const Offset(0, 400));
        await tester.pumpAndSettle();
      });
      expect((compact(), edge()), (false, false));
      expect(up['WorkspaceShell'], isNull);
      for (final screen in screens) {
        expect(up[screen], isNull, reason: screen);
      }
    });

    testWidgets('each tab remembers how far it was scrolled', (tester) async {
      await render(tester, size: const Size(390, 600));
      bool edge() =>
          tester.widget<TitleBarEdge>(find.byType(TitleBarEdge)).visible;
      await go(tester, 'Más');
      await tester.drag(
        find.byType(Scrollable).hitTestable().first,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      expect(edge(), isTrue);
      // En otra pestaña, arriba del todo, no hay línea; al volver, sigue.
      await go(tester, 'Billetera');
      expect(edge(), isFalse);
      await go(tester, 'Más');
      expect(edge(), isTrue);
    });

    testWidgets('changing tabs leaves the hidden ones alone', (tester) async {
      await render(tester);
      await go(tester, 'Movimientos');
      await go(tester, 'Estadísticas');

      // De Estadísticas a Más: Billetera y Movimientos ni se ven ni cambian.
      final toMore = await buildsDuring(() => go(tester, 'Más'));
      expect(toMore['HomeScreen'], isNull);
      expect(toMore['MovementsScreen'], isNull);
      expect(toMore['MoreScreen'], isNotNull);

      // Al volver a Billetera se pone al día ella, no las demás.
      final toHome = await buildsDuring(() => go(tester, 'Billetera'));
      expect(toHome['HomeScreen'], isNotNull);
      expect(toHome['MovementsScreen'], isNull);
      expect(toHome['StatisticsScreen'], isNull);
      expect(find.text('Tienes en total'), findsOneWidget);
    });
  });

  group('the amount of a new movement', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showQuickAdd(
                  context,
                  workspace: space,
                  finance: QuickFinance(),
                  repository: FakeMovements(),
                  usage: MemoryUsageStore(),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
    }

    FilledButton save(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byType(FilledButton).first);

    testWidgets('a key redraws the figure, not the whole sheet', (
      tester,
    ) async {
      await open(tester);
      final typed = await buildsDuring(() => typeAmount(tester, '1250'));
      expect(shownInAmount(tester), '1,250');
      // Solo se toca lo que se calcula con la cifra.
      expect(typed['QuickAddSheet'], isNull);
      expect(typed['CategoryTiles'], isNull);
      expect(typed['MovementTypeSelector'], isNull);
      expect(typed['AmountKeypad'], isNull);
    });

    testWidgets('once something is typed, closing asks first', (tester) async {
      await open(tester);
      bool free() => tester
          .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope).last)
          .canPop;
      expect(free(), isTrue);
      // Lo decide la primera tecla, también sin rehacer la hoja.
      final typed = await buildsDuring(() => typeAmount(tester, '7'));
      expect(typed['QuickAddSheet'], isNull);
      expect(free(), isFalse);
      await tester.tap(find.byKey(amountKeypadKey(amountKeypadDelete)));
      await tester.pump();
      expect(free(), isTrue);
    });

    testWidgets('what is worked out from the amount follows every key', (
      tester,
    ) async {
      await open(tester);
      double size() => tester.widget<TextField>(amountField).style!.fontSize!;
      Future<void> press(String key) async {
        await tester.tap(find.byKey(amountKeypadKey(key)));
        await tester.pump();
      }

      // Un cero ya es algo escrito, pero aún no es un importe.
      await typeAmount(tester, '0');
      expect(find.text('Escribe el importe'), findsOneWidget);
      expect(find.textContaining('Faltan'), findsNothing);
      // Con la segunda tecla la hoja ya no se rehace entera, y aun así el
      // botón y la cuenta se enteran.
      await typeAmount(tester, '5');
      expect(find.text('Escribe el importe'), findsNothing);
      expect(find.text('Elige una categoría'), findsOneWidget);
      expect(find.text('Faltan L 5.00'), findsOneWidget);
      await typeAmount(tester, '0');
      expect(find.text('Faltan L 50.00'), findsOneWidget);

      await tester.tap(find.text('Comida'));
      await tester.pump();
      expect(save(tester).onPressed, isNotNull);

      // La cifra larga se encoge sola.
      await typeAmount(tester, '12345');
      expect(shownInAmount(tester), '5,012,345');
      expect(size(), 42);
      expect(find.text('Faltan L 5,012,345.00'), findsOneWidget);

      // Y al borrarla todo vuelve a pedir el importe.
      for (var i = 0; i < 7; i++) {
        await press(amountKeypadDelete);
      }
      expect(shownInAmount(tester), isEmpty);
      expect(size(), 48);
      expect(save(tester).onPressed, isNull);
      expect(find.text('Escribe el importe'), findsOneWidget);
      expect(find.textContaining('Faltan'), findsNothing);
    });
  });
}
