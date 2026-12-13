import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/games/equilibrio/equilibrio_puzzle.dart';
import 'package:money_manager/features/games/equilibrio/equilibrio_view.dart';
import 'package:money_manager/features/games/games_screen.dart';
import 'package:money_manager/features/games/games_store.dart';
import 'package:money_manager/features/games/puzzle_screen.dart';
import 'package:money_manager/features/games/ruta/ruta_view.dart';
import 'package:money_manager/features/games/waiting_games.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final today = DateTime(2026, 12, 13, 10);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GamesStore.instance.reset();
    PuzzleSessions.reset();
    WaitingGames.reset();
    MascotStore.instance.reset();
  });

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
    Size size = const Size(390, 844),
    bool reduce = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(brightness),
        builder: (context, inner) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: inner!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await settle(tester);
  }

  group('GamesStore', () {
    test('the streak counts days with a daily win and survives until '
        'tomorrow ends', () async {
      final store = GamesStore();
      await store.load();
      Future<void> win(DateTime day, {bool daily = true}) => store.recordWin(
        PuzzleGame.ruta,
        daily: daily,
        seconds: 60,
        hints: 0,
        now: day,
      );
      await win(DateTime(2026, 12, 10));
      await win(DateTime(2026, 12, 11));
      await win(DateTime(2026, 12, 12), daily: false);
      expect(store.streak(DateTime(2026, 12, 11)), 2);
      // Una libre no suma; hoy todavía no se juega, pero ayer sí vale.
      expect(store.streak(DateTime(2026, 12, 12)), 2);
      expect(store.streak(DateTime(2026, 12, 13)), 0);
      final week = store.week(DateTime(2026, 12, 11));
      // Lunes 7 de diciembre: jueves 10 y viernes 11.
      expect(week, [false, false, false, true, true, false, false]);
    });

    test('a win with hints is solved but not the best time', () async {
      final store = GamesStore();
      await store.load();
      final first = await store.recordWin(
        PuzzleGame.equilibrio,
        daily: true,
        seconds: 40,
        hints: 2,
        now: today,
      );
      expect(first.previousBest, isNull);
      expect(store.best(PuzzleGame.equilibrio), isNull);
      expect(store.solvedToday(PuzzleGame.equilibrio, today), 40);
      final clean = await store.recordWin(
        PuzzleGame.equilibrio,
        daily: false,
        seconds: 90,
        hints: 0,
        now: today,
      );
      expect(clean.record, isTrue);
      expect(store.best(PuzzleGame.equilibrio), 90);
      // Se guarda y se lee de nuevo.
      final again = GamesStore();
      await again.load();
      expect(again.best(PuzzleGame.equilibrio), 90);
      expect(again.solvedToday(PuzzleGame.equilibrio, today), 40);
    });
  });

  group('Juegos', () {
    testWidgets('shows the streak and the three games', (tester) async {
      await render(tester, GamesScreen(now: () => today));
      expect(find.text('Juegos'), findsOneWidget);
      expect(find.text('Empieza tu racha'), findsOneWidget);
      expect(find.text('Equilibrio'), findsOneWidget);
      expect(find.text('La ruta del pisto'), findsOneWidget);
      expect(find.text('Junta pisto'), findsOneWidget);
      expect(find.text('Partida del día'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a solved daily shows its time and lights the streak', (
      tester,
    ) async {
      await GamesStore.instance.load();
      await GamesStore.instance.recordWin(
        PuzzleGame.ruta,
        daily: true,
        seconds: 83,
        hints: 0,
        now: today,
      );
      await render(tester, GamesScreen(now: () => today));
      expect(find.text('Resuelta hoy en 1:23'), findsOneWidget);
      expect(find.text('1 día de racha'), findsOneWidget);
      expect(
        find.text('¡Hoy ya jugaste! Vuelve mañana para seguir.'),
        findsOneWidget,
      );
    });

    for (final brightness in Brightness.values) {
      testWidgets('fits a small phone ($brightness)', (tester) async {
        await render(
          tester,
          GamesScreen(now: () => today),
          brightness: brightness,
          size: const Size(320, 568),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Equilibrio', () {
    testWidgets('taps cycle a cell, a mistake is explained, and hints solve '
        'it to the result', (tester) async {
      await render(
        tester,
        PuzzleScreen(game: PuzzleGame.equilibrio, now: () => today),
      );
      expect(find.text('Partida del día · 13 dic'), findsOneWidget);
      expect(find.byType(EquilibrioBoardView), findsOneWidget);
      final board = PuzzleSessions.equilibrio(today);
      final free = List.generate(
        36,
        (i) => i,
      ).firstWhere((i) => !board.isGiven(i));
      final row = free ~/ 6 + 1, col = free % 6 + 1;
      await tester.tap(
        find.bySemanticsLabel(RegExp('^Fila $row, columna $col: vacía')),
      );
      await settle(tester);
      expect(board.marks[free], EquilibrioMark.income);
      expect(
        find.bySemanticsLabel(RegExp('^Fila $row, columna $col: ingreso')),
        findsOneWidget,
      );
      // Deshacer la deja vacía.
      await tester.tap(find.text('Deshacer'));
      await settle(tester);
      expect(board.marks[free], EquilibrioMark.empty);

      // Una casilla dada no cambia.
      final given = board.puzzle.givens.first;
      final before = board.marks[given];
      await tester.tap(
        find.bySemanticsLabel(
          RegExp('^Fila ${given ~/ 6 + 1}, columna ${given % 6 + 1}:.*dada'),
        ),
      );
      await settle(tester);
      expect(board.marks[given], before);

      // Con pistas se resuelve: la ola y luego el resultado.
      while (!board.solved) {
        await tester.tap(find.text('Pista'));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await settle(tester, 3);
      expect(find.text('¡Cuadró!'), findsOneWidget);
      expect(find.text('Jugar otra (libre)'), findsOneWidget);
      expect(
        GamesStore.instance.solvedToday(PuzzleGame.equilibrio, today),
        isNotNull,
      );
      // Con pistas no hay mejor tiempo.
      expect(find.text('—'), findsOneWidget);

      await tester.tap(find.text('Jugar otra (libre)'));
      await settle(tester);
      expect(find.text('Partida libre'), findsOneWidget);
      expect(find.byType(EquilibrioBoardView), findsOneWidget);
      // Un tablero nuevo, sin el «¡Todo cuadra!» de la partida anterior.
      expect(find.text('¡Todo cuadra!'), findsNothing);
      expect(
        find.text('Toca una casilla: vacía → ingreso → gasto.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('three expenses in a row are marked and explained', (
      tester,
    ) async {
      final puzzle = EquilibrioPuzzle(
        solution: EquilibrioPuzzle.generate(math.Random(1)).solution,
        givens: const {},
      );
      final board = EquilibrioBoard(puzzle);
      await render(
        tester,
        Padding(
          padding: const EdgeInsets.all(20),
          child: EquilibrioBoardView(
            board: board,
            onChanged: () {},
            onSolved: () {},
          ),
        ),
      );
      for (final col in [1, 2, 3]) {
        for (var i = 0; i < 2; i++) {
          await tester.tap(
            find.bySemanticsLabel(RegExp('^Fila 1, columna $col:')),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
      }
      await settle(tester);
      expect(find.text('Tres gastos seguidos en la fila 1'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^Fila 1, columna 2: gasto, con error')),
        findsOneWidget,
      );
    });

    testWidgets('a daily already solved offers a free one', (tester) async {
      await GamesStore.instance.load();
      await GamesStore.instance.recordWin(
        PuzzleGame.equilibrio,
        daily: true,
        seconds: 75,
        hints: 0,
        now: today,
      );
      await render(
        tester,
        PuzzleScreen(game: PuzzleGame.equilibrio, now: () => today),
      );
      expect(find.text('Ya resolviste la de hoy'), findsOneWidget);
      await tester.tap(find.text('Jugar una libre'));
      await settle(tester);
      expect(find.text('Partida libre'), findsOneWidget);
    });
  });

  group('La ruta del pisto', () {
    testWidgets('dragging from 1 draws the route; skipping a coin is refused; '
        'the full route wins', (tester) async {
      await render(
        tester,
        PuzzleScreen(game: PuzzleGame.ruta, now: () => today),
      );
      final board = PuzzleSessions.ruta(today);
      final puzzle = board.puzzle;
      final rect = tester.getRect(
        find.bySemanticsLabel(RegExp('^Tablero de 6 por 6')),
      );
      final step = rect.width / 6;
      Offset at(int cell) =>
          rect.topLeft +
          Offset((cell % 6 + .5) * step, (cell ~/ 6 + .5) * step);

      expect(
        find.text('Empieza en la moneda 1 y arrastra el dedo.'),
        findsOneWidget,
      );
      // Arrastrar por los primeros pasos de la solución.
      final gesture = await tester.startGesture(at(puzzle.solution[0]));
      for (final cell in puzzle.solution.take(6).skip(1)) {
        await gesture.moveTo(at(cell));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await gesture.up();
      await settle(tester);
      expect(board.path, puzzle.solution.take(6));
      expect(find.textContaining('6 de 36 casillas'), findsOneWidget);

      // Volver sobre el trazo lo recorta.
      await tester.tapAt(at(puzzle.solution[3]));
      await settle(tester);
      expect(board.path, puzzle.solution.take(4));

      // Una moneda que no toca (la última) no deja entrar.
      final last = puzzle.numbers.entries
          .firstWhere((e) => e.value == puzzle.last)
          .key;
      await tester.tapAt(at(last));
      await settle(tester);
      expect(board.path, isNot(contains(last)));
      // Volver a donde iba.
      await tester.tapAt(at(puzzle.solution[3]));
      await settle(tester);
      expect(board.path, puzzle.solution.take(4));

      // Terminar con pistas: el brillo y luego el resultado.
      while (!board.solved) {
        await tester.tap(find.text('Pista'));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await settle(tester, 3);
      expect(find.text('¡Ruta completa!'), findsOneWidget);
      await tester.tap(find.text('Jugar otra (libre)'));
      await settle(tester);
      expect(
        find.text('Empieza en la moneda 1 y arrastra el dedo.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('without moving the clock stays still', (tester) async {
      await render(
        tester,
        PuzzleScreen(game: PuzzleGame.ruta, now: () => today),
      );
      await settle(tester, 3);
      expect(find.text('0:00'), findsOneWidget);
      expect(find.byType(RutaBoardView), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      testWidgets('fits a small phone and large text ($brightness)', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final game in PuzzleGame.values) {
          await render(
            tester,
            PuzzleScreen(game: game, now: () => today),
            brightness: brightness,
            size: const Size(320, 568),
          );
          expect(tester.takeException(), isNull, reason: game.name);
        }
      });
    }
  });

  group('waiting', () {
    testWidgets('choose a puzzle while the server wakes; an unfinished daily '
        'is reported once', (tester) async {
      await render(
        tester,
        WaitingGames(closing: false, now: () => today),
        size: const Size(390, 600),
      );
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
      expect(PuzzleSessions.ruta(today).path, hasLength(1));

      await tester.tap(find.text('Equilibrio'));
      await settle(tester);
      expect(find.byType(EquilibrioBoardView), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
