import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/core/theme/tokens.g.dart';
import 'package:money_manager/features/games/daily_tile.dart';
import 'package:money_manager/features/games/equilibrio/equilibrio_puzzle.dart';
import 'package:money_manager/features/games/equilibrio/equilibrio_view.dart';
import 'package:money_manager/features/games/game_widgets.dart';
import 'package:money_manager/features/games/games_screen.dart';
import 'package:money_manager/features/games/games_store.dart';
import 'package:money_manager/features/games/puzzle_screen.dart';
import 'package:money_manager/features/games/puzzle_sessions.dart';
import 'package:money_manager/features/games/ruta/ruta_puzzle.dart';
import 'package:money_manager/features/games/ruta/ruta_view.dart';
import 'package:money_manager/features/games/waiting_games.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'more_screen_test.dart' show expectWholeTexts, loadFonts;

void main() {
  final today = DateTime(2026, 12, 13, 10);
  final store = GamesStore.instance;
  final sessions = PuzzleSessions.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store.reset();
    sessions.reset();
    WaitingGames.reset();
    MascotStore.instance.reset();
  });

  EquilibrioBoard equilibrio([DateTime? day]) =>
      sessions.daily(PuzzleGame.equilibrio, day ?? today).board
          as EquilibrioBoard;
  RutaBoard ruta([DateTime? day]) =>
      sessions.daily(PuzzleGame.ruta, day ?? today).board as RutaBoard;

  Future<PuzzleWin> win(
    PuzzleGame game, {
    DateTime? day,
    int seconds = 83,
    int hints = 0,
  }) => store.recordWin(
    game,
    day: day ?? today,
    seconds: seconds,
    hints: hints,
    now: today,
  );

  /// Las miniaturas y el reloj se mueven sin parar: sin pumpAndSettle.
  Future<void> settle(WidgetTester tester, [int seconds = 1]) async {
    await tester.pump();
    for (var i = 0; i < seconds * 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> render(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
    ThemeData? theme,
    Size size = const Size(390, 844),
    double scale = 1,
    bool reduce = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? pistoTheme(brightness),
        builder: (context, inner) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduce,
            textScaler: TextScaler.linear(scale),
          ),
          child: inner!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await settle(tester);
  }

  PuzzleScreen puzzle(PuzzleGame game, {DateTime Function()? now}) =>
      PuzzleScreen(
        key: ValueKey(game),
        game: game,
        now: now ?? () => today,
        random: math.Random(4),
      );

  Finder cell(int i) => find.bySemanticsLabel(
    RegExp('^Fila ${i ~/ 6 + 1}, columna ${i % 6 + 1}:'),
  );

  /// Pide pistas hasta la última y suelta el control en plena celebración.
  Future<void> solve(WidgetTester tester, PuzzleGame game) async {
    final board = game == PuzzleGame.ruta ? ruta() : equilibrio();
    while (!board.solved) {
      await tester.tap(find.text('Pista'));
      await tester.pump(const Duration(milliseconds: 30));
    }
  }

  void send(WidgetTester tester, List<AppLifecycleState> states) {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  const away = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const back = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  group('portada', () {
    testWidgets('shows the streak, today\'s two boards and Junta pisto', (
      tester,
    ) async {
      await render(tester, GamesScreen(now: () => today));
      expect(find.text('Juegos'), findsOneWidget);
      expect(find.text('Empieza tu racha'), findsOneWidget);
      expect(find.text('Las de hoy'), findsOneWidget);
      expect(find.text('Equilibrio'), findsOneWidget);
      expect(find.text('La ruta'), findsOneWidget);
      expect(find.text('Junta pisto'), findsOneWidget);
      expect(find.text('Sin empezar'), findsNWidgets(2));
      // Sin nada resuelto no hay marcas que enseñar.
      expect(find.text('Tus marcas'), findsNothing);
      // Lado a lado y con su tablero de verdad.
      final boards = tester.widgetList<PuzzleMini>(find.byType(PuzzleMini));
      expect(boards.map((mini) => mini.board), [equilibrio(), ruta()]);
      final tiles = [
        for (final tile in find.byType(DailyTile).evaluate())
          tester.getRect(find.byWidget(tile.widget)),
      ];
      expect(tiles[0].top, tiles[1].top);
      expect(tiles[0].size, tiles[1].size);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a half-played one says so and a solved one its time and '
        'hints', (tester) async {
      await win(PuzzleGame.equilibrio, hints: 1);
      for (final cell in ruta().puzzle.solution.take(18)) {
        ruta().touch(cell);
      }
      await render(tester, GamesScreen(now: () => today));
      expect(find.text('En 1:23'), findsOneWidget);
      expect(find.text('1 pista'), findsOneWidget);
      expect(find.text('A medias, 0:00'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .5,
      );
      expect(find.text('1 día de racha'), findsOneWidget);
      expect(find.text('Hoy ya cuenta. Te falta La ruta.'), findsOneWidget);
      await win(PuzzleGame.ruta);
      await settle(tester);
      expect(
        find.text('¡Las dos de hoy, resueltas! Mañana hay nuevas.'),
        findsOneWidget,
      );
    });

    testWidgets('your marks: the longest streak and each best time', (
      tester,
    ) async {
      for (var day = 1; day <= 4; day++) {
        await win(PuzzleGame.ruta, day: DateTime(2026, 12, day), seconds: 200);
      }
      await render(tester, GamesScreen(now: () => today));
      expect(find.text('Empieza tu racha'), findsOneWidget);
      expect(find.text('Tus marcas'), findsOneWidget);
      expect(find.text('4 días'), findsOneWidget);
      expect(find.text('3:20'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('the board is up to date after playing', (tester) async {
      await render(tester, GamesScreen(now: () => today));
      await tester.tap(find.text('Equilibrio'));
      await settle(tester);
      expect(find.byType(PuzzleScreen), findsOneWidget);
      await tester.tap(find.text('Pista'));
      await settle(tester);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await settle(tester);
      expect(find.text('A medias, 0:00'), findsOneWidget);
      expect(find.text('Sin empezar'), findsOneWidget);
    });
  });

  group('Equilibrio', () {
    testWidgets('taps cycle a cell, given ones stay, and hints solve it to '
        'the result', (tester) async {
      await render(tester, puzzle(PuzzleGame.equilibrio));
      expect(find.text('Partida del día · 13 dic'), findsOneWidget);
      final board = equilibrio();
      final free = List.generate(
        36,
        (i) => i,
      ).firstWhere((i) => !board.isGiven(i));
      await tester.tap(cell(free));
      await settle(tester);
      expect(board.marks[free], EquilibrioMark.income);
      expect(
        find.bySemanticsLabel(RegExp('columna ${free % 6 + 1}: ingreso')),
        findsWidgets,
      );
      // Deshacer la deja vacía.
      await tester.tap(find.text('Deshacer'));
      await settle(tester);
      expect(board.marks[free], EquilibrioMark.empty);

      final given = board.puzzle.givens.first;
      final before = board.marks[given];
      await tester.tap(cell(given));
      await settle(tester);
      expect(board.marks[given], before);

      await solve(tester, PuzzleGame.equilibrio);
      final hints = board.hints;
      await settle(tester, 3);
      expect(find.text('¡Cuadró!'), findsOneWidget);
      expect(
        find.textContaining('con $hints pistas', findRichText: true),
        findsOneWidget,
      );
      expect(store.solvedToday(PuzzleGame.equilibrio, today), isNotNull);
      // Con pistas no hay mejor tiempo.
      expect(find.text('—'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a hint explains itself and lights what it leans on', (
      tester,
    ) async {
      await render(tester, puzzle(PuzzleGame.equilibrio));
      final (cell, mark, why) = EquilibrioPuzzle.next(equilibrio().marks)!;
      await tester.tap(find.text('Pista'));
      await settle(tester);
      expect(equilibrio().marks[cell], mark);
      expect(find.text(why.describe(mark)), findsOneWidget);
      // La frase se va con la siguiente jugada.
      await tester.tap(find.text('Deshacer'));
      await settle(tester);
      expect(find.text(why.describe(mark)), findsNothing);
      expect(
        find.text('Toca una casilla: vacía → ingreso → gasto.'),
        findsOneWidget,
      );
    });

    Future<EquilibrioBoard> empty(WidgetTester tester) async {
      final board = EquilibrioBoard(
        EquilibrioPuzzle(
          solution: EquilibrioPuzzle.generate(math.Random(1)).solution,
          givens: const {},
        ),
      );
      await render(
        tester,
        Padding(
          padding: const EdgeInsets.all(20),
          child: EquilibrioBoardView(
            board: board,
            onChanged: () {},
            onWon: () {},
            onCelebrated: () {},
          ),
        ),
      );
      return board;
    }

    testWidgets('a mistake is explained once one stops tapping, not on the '
        'way to «gasto»', (tester) async {
      final board = await empty(tester);
      // Ingreso, ingreso y, camino de «gasto», un tercer ingreso de paso.
      await tester.tap(cell(0));
      await tester.tap(cell(1));
      await tester.tap(cell(2));
      await tester.pump(const Duration(milliseconds: 300));
      expect(board.issues().cells, {0, 1, 2});
      expect(find.byIcon(LucideIcons.circleAlert), findsNothing);
      await tester.tap(cell(2));
      await settle(tester);
      expect(board.marks[2], EquilibrioMark.expense);
      expect(find.byIcon(LucideIcons.circleAlert), findsNothing);

      // Si se queda así, sí lo dice.
      await tester.tap(cell(2));
      await tester.tap(cell(2));
      await settle(tester);
      expect(find.text('Tres ingresos seguidos en la fila 1'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^Fila 1, columna 2: ingreso, con error')),
        findsOneWidget,
      );
      // Y al arreglarlo se quita en el acto.
      await tester.tap(cell(2));
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('con error')), findsNothing);
    });

    testWidgets('the sign on a coin is legible in every theme', (tester) async {
      double contrast(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return (math.max(x, y) + .05) / (math.min(x, y) + .05);
      }

      for (final tokens in PistoTokens.themes) {
        for (final (brightness, palette) in [
          (Brightness.light, tokens.light),
          (Brightness.dark, tokens.dark),
        ]) {
          final theme = pistoTheme(brightness, palette: palette);
          await render(tester, puzzle(PuzzleGame.equilibrio), theme: theme);
          final colors = PistoColors.of(
            tester.element(find.byType(EquilibrioBoardView)),
          );
          for (final (icon, fill) in [
            (LucideIcons.plus, colors.income),
            (LucideIcons.minus, colors.negative),
          ]) {
            expect(
              contrast(
                tester.widget<Icon>(find.byIcon(icon).first).color!,
                fill,
              ),
              greaterThan(4.5),
              reason: '${tokens.id} $brightness $icon',
            );
          }
        }
      }
    });
  });

  group('La ruta del pisto', () {
    Offset Function(int) places(WidgetTester tester) {
      final rect = tester.getRect(
        find.bySemanticsLabel(RegExp('^Tablero de 6 por 6')),
      );
      final step = rect.width / 6;
      return (cell) =>
          rect.topLeft +
          Offset((cell % 6 + .5) * step, (cell ~/ 6 + .5) * step);
    }

    testWidgets('dragging from 1 draws the route; going back cuts it and '
        '«Deshacer» returns it; the full route wins', (tester) async {
      await render(tester, puzzle(PuzzleGame.ruta));
      final board = ruta();
      final solution = board.puzzle.solution;
      final at = places(tester);
      expect(
        find.text('Empieza en la moneda 1 y arrastra el dedo.'),
        findsOneWidget,
      );
      final gesture = await tester.startGesture(at(solution[0]));
      for (final cell in solution.take(6).skip(1)) {
        await gesture.moveTo(at(cell));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await gesture.up();
      await settle(tester);
      expect(board.path, solution.take(6));
      expect(find.textContaining('6 de 36 casillas'), findsOneWidget);

      // Un toque sobre el trazo lo recorta; deshacer lo devuelve entero.
      await tester.tapAt(at(solution[2]));
      await settle(tester);
      expect(board.path, solution.take(3));
      await tester.tap(find.text('Deshacer'));
      await settle(tester);
      expect(board.path, solution.take(6));

      await solve(tester, PuzzleGame.ruta);
      await settle(tester, 3);
      expect(find.text('¡Ruta completa!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refused cell says why; brushing past it does not', (
      tester,
    ) async {
      await render(tester, puzzle(PuzzleGame.ruta));
      final board = ruta();
      final solution = board.puzzle.solution, numbers = board.puzzle.numbers;
      final at = places(tester);
      final plain = List.generate(
        36,
        (i) => i,
      ).firstWhere((i) => !numbers.containsKey(i));
      await tester.tapAt(at(plain));
      await settle(tester);
      expect(find.text('Empieza en la moneda 1.'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);

      await tester.tapAt(at(solution[0]));
      await settle(tester);
      expect(find.byIcon(LucideIcons.circleAlert), findsNothing);
      final four = numbers.entries.firstWhere((e) => e.value == 4).key;
      await tester.tapAt(at(four));
      await settle(tester);
      expect(find.text('Primero va la moneda 2.'), findsOneWidget);
      expect(board.path, [solution[0]]);

      // Arrastrando, el dedo pasa por encima de casillas lejanas sin regaños.
      await tester.tapAt(at(solution[1]));
      await settle(tester);
      final far = List.generate(36, (i) => i).firstWhere(
        (i) =>
            !numbers.containsKey(i) &&
            !board.path.contains(i) &&
            i ~/ 6 != solution[1] ~/ 6 &&
            i % 6 != solution[1] % 6,
      );
      final gesture = await tester.startGesture(at(solution[1]));
      await gesture.moveTo(at(far));
      await settle(tester);
      expect(find.byIcon(LucideIcons.circleAlert), findsNothing);
      await gesture.up();
      await tester.tapAt(at(far));
      await settle(tester);
      expect(
        find.text('Sigue por una casilla pegada a la alcancía.'),
        findsOneWidget,
      );
    });

    testWidgets('can be played with a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await render(tester, puzzle(PuzzleGame.ruta));
      final board = ruta();
      for (final i in board.puzzle.solution.take(5)) {
        final node = tester.getSemantics(cell(i));
        expect(node.flagsCollection.isButton, isTrue);
        tester.binding.performSemanticsAction(
          SemanticsActionEvent(
            type: SemanticsAction.tap,
            nodeId: node.id,
            viewId: tester.view.viewId,
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(board.path, board.puzzle.solution.take(5));
      expect(
        find.bySemanticsLabel(RegExp('moneda 1, paso 1 del trazo')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('aquí va el trazo')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without moving the clock stays still', (tester) async {
      await render(tester, puzzle(PuzzleGame.ruta));
      await settle(tester, 3);
      expect(find.text('0:00'), findsOneWidget);
      expect(find.byType(RutaBoardView), findsOneWidget);
      expect(sessions.daily(PuzzleGame.ruta, today).clock.running, isFalse);
    });
  });

  group('partida', () {
    testWidgets('leaving in the middle of the celebration keeps the win', (
      tester,
    ) async {
      for (final game in PuzzleGame.values) {
        await render(tester, puzzle(game));
        await solve(tester, game);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
        expect(store.solvedToday(game, today), isNotNull, reason: game.name);
      }
      expect(store.streak(today), 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('finishing after midnight counts for the day it is from', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 13, 23, 58);
      await render(tester, puzzle(PuzzleGame.ruta, now: () => now));
      await tester.tap(find.text('Pista'));
      now = DateTime(2026, 12, 14, 0, 4);
      await solve(tester, PuzzleGame.ruta);
      await settle(tester, 3);
      expect(find.text('¡Ruta completa!'), findsOneWidget);
      expect(store.solvedToday(PuzzleGame.ruta, today), isNotNull);
      expect(store.solvedToday(PuzzleGame.ruta, now), isNull);
      expect(store.streak(now), 1);
    });

    testWidgets('it is saved while playing and comes back after closing the '
        'app', (tester) async {
      await render(tester, puzzle(PuzzleGame.ruta));
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Pista'));
        await tester.pump(const Duration(milliseconds: 50));
      }
      final path = [...ruta().path];
      await settle(tester);
      // La app se cerró de golpe, sin salir del juego: en memoria no queda nada.
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('pisto.games.sessions');
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      await prefs.setString('pisto.games.sessions', saved!);
      store.reset();
      sessions.reset();
      await render(tester, puzzle(PuzzleGame.ruta));
      expect(ruta().path, path);
      expect(ruta().hints, 4);
      expect(find.textContaining('4 de 36 casillas'), findsOneWidget);
    });

    testWidgets('the clock stops in the background, also in a free one', (
      tester,
    ) async {
      addTearDown(() => send(tester, const [AppLifecycleState.resumed]));
      await win(PuzzleGame.ruta);
      await win(PuzzleGame.equilibrio);
      await render(tester, puzzle(PuzzleGame.ruta));
      await tester.tap(find.text('Jugar una libre'));
      await settle(tester);
      await tester.tap(find.text('Pista'));
      await settle(tester);
      final clock = sessions.free(PuzzleGame.ruta)!.clock;
      expect(clock.running, isTrue);
      send(tester, away);
      expect(clock.running, isFalse);
      send(tester, back);
      expect(clock.running, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(clock.running, isFalse);
    });

    testWidgets('«Cómo se juega» folds once one has played', (tester) async {
      const rule = 'Nunca tres iguales seguidos.';
      await render(tester, puzzle(PuzzleGame.equilibrio));
      expect(find.text(rule), findsOneWidget);
      await tester.tap(find.text('Pista'));
      await settle(tester);
      // Mientras juega la primera no se le cierra.
      expect(find.text(rule), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await render(tester, puzzle(PuzzleGame.equilibrio));
      expect(find.text(rule), findsNothing);
      await tester.tap(find.text('Cómo se juega'));
      await settle(tester);
      expect(find.text(rule), findsOneWidget);
    });
  });

  group('final', () {
    testWidgets('goes on with the other one of today, in the same screen', (
      tester,
    ) async {
      await render(tester, puzzle(PuzzleGame.equilibrio));
      await solve(tester, PuzzleGame.equilibrio);
      await settle(tester, 3);
      await tester.tap(find.text('Seguir con La ruta de hoy'));
      await settle(tester);
      expect(find.text('La ruta del pisto'), findsOneWidget);
      expect(find.byType(RutaBoardView), findsOneWidget);
      expect(find.byType(EquilibrioBoardView), findsNothing);
      await solve(tester, PuzzleGame.ruta);
      await settle(tester, 3);
      expect(find.text('¡Ruta completa!'), findsOneWidget);
      // Ya no falta ninguna.
      expect(find.textContaining('Seguir con'), findsNothing);
      expect(find.text('Jugar una libre'), findsOneWidget);
    });

    testWidgets('a daily already solved offers free ones by level', (
      tester,
    ) async {
      await win(PuzzleGame.equilibrio, seconds: 75);
      await win(PuzzleGame.ruta);
      await render(tester, puzzle(PuzzleGame.equilibrio));
      expect(find.text('Ya resolviste la de hoy'), findsOneWidget);
      expect(
        find.text('Te tomó 1:15, sin pistas. Mañana hay una nueva.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Difícil'));
      await settle(tester);
      expect(find.text('Partida libre · Difícil'), findsOneWidget);
      final free = sessions.startFree(
        PuzzleGame.equilibrio,
        level: PuzzleLevel.dificil,
        random: math.Random(4),
      );
      expect(
        (free.board as EquilibrioBoard).puzzle.givens.length,
        lessThan(12),
      );
      expect(store.level, PuzzleLevel.dificil);
    });

    testWidgets('a free one left halfway can be resumed', (tester) async {
      await win(PuzzleGame.ruta);
      await win(PuzzleGame.equilibrio);
      await render(tester, puzzle(PuzzleGame.ruta));
      expect(find.textContaining('Seguir la libre'), findsNothing);
      await tester.tap(find.text('Jugar una libre'));
      await settle(tester);
      expect(find.text('Partida libre'), findsOneWidget);
      for (var i = 0; i < 9; i++) {
        await tester.tap(find.text('Pista'));
        await tester.pump(const Duration(milliseconds: 50));
      }
      final board = sessions.free(PuzzleGame.ruta)!.board;
      await tester.pumpWidget(const SizedBox());
      await render(tester, puzzle(PuzzleGame.ruta));
      await tester.tap(find.text('Seguir la libre que dejaste, al 25 %'));
      await settle(tester);
      expect(
        tester.widget<RutaBoardView>(find.byType(RutaBoardView)).board,
        same(board),
      );
    });
  });

  testWidgets('cards, «Deshacer» and «Pista» are buttons for a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    SemanticsNode node(Pattern label) =>
        tester.getSemantics(find.bySemanticsLabel(label).first);
    await win(PuzzleGame.equilibrio, hints: 2);
    await render(tester, GamesScreen(now: () => today));
    for (final label in [
      'Equilibrio, la partida de hoy: resuelta en 1:23, con 2 pistas',
      'La ruta del pisto, la partida de hoy: sin empezar',
      RegExp('^Junta pisto\n'),
    ]) {
      final data = node(label).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue, reason: '$label');
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: '$label');
    }
    await render(tester, puzzle(PuzzleGame.ruta));
    for (final label in ['Deshacer', 'Pista', 'Cómo se juega']) {
      final data = node(label).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue, reason: label);
    }
    expect(
      node('Deshacer').getSemanticsData().hasAction(SemanticsAction.tap),
      isFalse,
    );
    handle.dispose();
  });

  group('waiting', () {
    Future<void> open(WidgetTester tester) => render(
      tester,
      WaitingGames(closing: false, now: () => today),
      size: const Size(390, 640),
    );

    testWidgets('choose a puzzle while the server wakes; an unfinished daily '
        'is reported once', (tester) async {
      await open(tester);
      expect(find.text('Junta pisto'), findsOneWidget);
      await tester.tap(find.text('La ruta'));
      await settle(tester);
      expect(find.byType(RutaBoardView), findsOneWidget);
      await tester.tap(find.text('Pista'));
      await settle(tester);
      expect(WaitingGames.game.started(), isTrue);
      expect(WaitingGames.takeUnfinished(), PuzzleGame.ruta);
      expect(WaitingGames.takeUnfinished(), isNull);
      // La misma partida sigue en Juegos.
      expect(ruta().path, hasLength(1));

      await tester.tap(find.text('Equilibrio'));
      await settle(tester);
      expect(find.byType(EquilibrioBoardView), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the server waking up in the middle of the celebration does '
        'not take the win', (tester) async {
      await open(tester);
      await tester.tap(find.text('Equilibrio'));
      await settle(tester);
      await solve(tester, PuzzleGame.equilibrio);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(store.solvedToday(PuzzleGame.equilibrio, today), isNotNull);
      // Resuelta: no hay nada a medias que avisar.
      expect(WaitingGames.takeUnfinished(), isNull);
    });

    testWidgets('switching games keeps each free one with its clock', (
      tester,
    ) async {
      addTearDown(() => send(tester, const [AppLifecycleState.resumed]));
      await win(PuzzleGame.ruta);
      await win(PuzzleGame.equilibrio);
      await open(tester);
      await tester.tap(find.text('La ruta'));
      await settle(tester);
      await tester.tap(find.text('Pista'));
      await settle(tester);
      final free = sessions.free(PuzzleGame.ruta)!;
      expect(free.clock.running, isTrue);
      send(tester, away);
      expect(free.clock.running, isFalse);
      send(tester, back);
      expect(free.clock.running, isTrue);

      await tester.tap(find.text('Equilibrio'));
      await settle(tester);
      expect(free.clock.running, isFalse);
      await tester.tap(find.text('Pista'));
      await settle(tester);
      await tester.tap(find.text('La ruta'));
      await settle(tester);
      // La misma partida, con el mismo reloj: no se empieza de cero.
      expect(sessions.free(PuzzleGame.ruta), same(free));
      expect(
        tester.widget<GameClockPill>(find.byType(GameClockPill)).clock,
        same(free.clock),
      );
      while (!free.board.solved) {
        await tester.tap(find.text('Pista'));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await settle(tester, 3);
      expect(find.text('¡Ruta completa!'), findsOneWidget);
      // Ganar una no borra la otra.
      expect(sessions.free(PuzzleGame.equilibrio), isNotNull);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('fits', () {
    setUpAll(loadFonts);

    for (final width in [320.0, 360.0, 412.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('nothing is cut at ${width.toInt()} px and ${scale}x', (
          tester,
        ) async {
          Future<void> check(Widget screen, String name) async {
            await render(tester, screen, size: Size(width, 2400), scale: scale);
            expect(tester.takeException(), isNull, reason: name);
            expectWholeTexts(tester, '$name $width px, ${scale}x');
          }

          await check(GamesScreen(now: () => today), 'portada');
          for (final game in PuzzleGame.values) {
            await check(puzzle(game), game.name);
            await tester.tap(find.text('Pista'));
            await settle(tester);
            expectWholeTexts(tester, '${game.name} pista ${scale}x');
          }
          await check(GamesScreen(now: () => today), 'a medias');
          await win(PuzzleGame.equilibrio, hints: 3);
          await check(GamesScreen(now: () => today), 'resuelta');
          await check(puzzle(PuzzleGame.equilibrio), 'ya resuelta');
          await render(
            tester,
            puzzle(PuzzleGame.ruta),
            size: Size(width, 2400),
            scale: scale,
          );
          await solve(tester, PuzzleGame.ruta);
          await settle(tester, 3);
          expect(find.text('¡Ruta completa!'), findsOneWidget);
          expect(tester.takeException(), isNull);
          expectWholeTexts(tester, 'final ${scale}x');
        });
      }
    }

    testWidgets('the longest error keeps its whole text', (tester) async {
      for (final scale in [1.0, 1.15, 1.3, 2.0]) {
        await render(
          tester,
          const Center(
            child: GameMessage(
              'Más de 3 ingresos en la columna 6',
              tone: GameTone.error,
            ),
          ),
          size: const Size(320, 568),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expectWholeTexts(tester, '${scale}x');
      }
    });
  });
}
