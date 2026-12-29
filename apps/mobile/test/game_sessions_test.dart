import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/mascot/achievements.dart';
import 'package:money_manager/features/games/equilibrio/equilibrio_puzzle.dart';
import 'package:money_manager/features/games/games_store.dart';
import 'package:money_manager/features/games/puzzle_sessions.dart';
import 'package:money_manager/features/games/ruta/ruta_puzzle.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final today = DateTime(2026, 12, 13, 10);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GamesStore.instance.reset();
  });

  /// Lo que se escribe en el teléfono va detrás de unas cuantas esperas.
  Future<void> written() => Future<void>.delayed(Duration.zero);

  Future<PuzzleWin> win(
    GamesStore store,
    DateTime? day, {
    PuzzleGame game = PuzzleGame.ruta,
    int seconds = 60,
    int hints = 0,
    DateTime? now,
    PuzzleLevel level = PuzzleLevel.normal,
  }) => store.recordWin(
    game,
    day: day,
    seconds: seconds,
    hints: hints,
    now: now ?? day ?? today,
    level: level,
  );

  group('racha y marcas', () {
    test('the streak counts days with a daily win and survives until '
        'tomorrow ends', () async {
      final store = GamesStore();
      await win(store, DateTime(2026, 12, 10));
      await win(store, DateTime(2026, 12, 11));
      await win(store, null, now: DateTime(2026, 12, 12));
      expect(store.streak(DateTime(2026, 12, 11)), 2);
      // Una libre no suma; hoy todavía no se juega, pero ayer sí vale.
      expect(store.streak(DateTime(2026, 12, 12)), 2);
      expect(store.streak(DateTime(2026, 12, 13)), 0);
      expect(store.bestStreak, 2);
      // Lunes 7 de diciembre: jueves 10 y viernes 11.
      expect(store.week(DateTime(2026, 12, 11)), [
        false,
        false,
        false,
        true,
        true,
        false,
        false,
      ]);
    });

    test('finishing after midnight counts for the day of the game', () async {
      final store = GamesStore();
      await win(store, DateTime(2026, 12, 12));
      // La del 13, terminada a las 0:05 del 14.
      final late = await win(
        store,
        DateTime(2026, 12, 13),
        now: DateTime(2026, 12, 14, 0, 5),
      );
      expect(late.streak, 2);
      expect(store.solvedToday(PuzzleGame.ruta, today), 60);
      // La del 14 sigue pendiente, y resolverla sigue la racha.
      expect(
        store.solvedToday(PuzzleGame.ruta, DateTime(2026, 12, 14, 0, 6)),
        isNull,
      );
      final next = await win(store, DateTime(2026, 12, 14, 20));
      expect(next.streak, 3);
    });

    test('a streak longer than 60 days comes back whole', () async {
      final store = GamesStore();
      for (var i = 0; i < 90; i++) {
        await win(store, DateTime(2026, 9, 1 + i));
      }
      final last = DateTime(2026, 9, 90);
      expect(store.streak(last), 90);
      final again = GamesStore();
      await again.load();
      expect(again.streak(last), 90);
      expect(again.bestStreak, 90);
    });

    test('old days outside the streak are dropped, not the best one', () async {
      final store = GamesStore();
      for (var i = 0; i < 5; i++) {
        await win(store, DateTime(2026, 6, 1 + i));
      }
      await win(store, DateTime(2026, 12, 13));
      final again = GamesStore();
      await again.load();
      expect(again.solvedToday(PuzzleGame.ruta, DateTime(2026, 6, 1)), isNull);
      expect(again.streak(today), 1);
      expect(again.bestStreak, 5);
    });

    test('a win with hints is solved but not the best time', () async {
      final store = GamesStore();
      final first = await win(
        store,
        today,
        game: PuzzleGame.equilibrio,
        seconds: 40,
        hints: 2,
      );
      expect(first.previousBest, isNull);
      expect(first.record, isFalse);
      expect(store.best(PuzzleGame.equilibrio), isNull);
      final clean = await win(
        store,
        null,
        game: PuzzleGame.equilibrio,
        seconds: 90,
      );
      expect(clean.record, isTrue);
      // Se guarda y se lee de nuevo.
      final again = GamesStore();
      await again.load();
      expect(again.best(PuzzleGame.equilibrio), 90);
      expect(again.solvedToday(PuzzleGame.equilibrio, today), 40);
      expect(again.hintsToday(PuzzleGame.equilibrio, today), 2);
      expect(again.knows(PuzzleGame.equilibrio), isTrue);
      expect(again.knows(PuzzleGame.ruta), isFalse);
    });

    test('each level has its own best time', () async {
      const game = PuzzleGame.equilibrio;
      final store = GamesStore();
      await win(store, today, game: game, seconds: 120);
      final easy = await win(
        store,
        null,
        game: game,
        seconds: 30,
        level: PuzzleLevel.facil,
      );
      expect(easy.previousBest, isNull);
      await store.useLevel(PuzzleLevel.facil);
      final again = GamesStore();
      await again.load();
      expect(again.best(game), 120);
      expect(again.best(game, PuzzleLevel.facil), 30);
      expect(again.best(game, PuzzleLevel.dificil), isNull);
      expect(again.level, PuzzleLevel.facil);
    });

    test('what was saved before still counts', () async {
      SharedPreferences.setMockInitialValues({
        'pisto.games': jsonEncode({
          'equilibrio': {
            'days': {'2026-12-10': 70, '2026-12-11': 65, '2026-12-12': 80},
            'best': 65,
          },
          'ruta': {'days': <String, int>{}, 'best': null},
        }),
      });
      final store = GamesStore();
      await store.load();
      expect(store.streak(today), 3);
      expect(store.bestStreak, 3);
      expect(store.best(PuzzleGame.equilibrio), 65);
      expect(store.knows(PuzzleGame.equilibrio), isTrue);
      expect(store.knows(PuzzleGame.ruta), isFalse);
      expect(
        store.hintsToday(PuzzleGame.equilibrio, DateTime(2026, 12, 12)),
        isNull,
      );
    });

    test('a win before the saved data arrives does not erase it', () async {
      SharedPreferences.setMockInitialValues({
        'pisto.games': jsonEncode({
          'ruta': {
            'days': {Achievements.dayKey(DateTime(2026, 12, 12)): 50},
            'best': 50,
          },
        }),
      });
      final result = await win(GamesStore(), today);
      expect(result.streak, 2);
      expect(result.previousBest, 50);
    });
  });

  group('partidas guardadas', () {
    test('half-played games come back after closing the app', () async {
      final before = PuzzleSessions();
      final ruta = before.daily(PuzzleGame.ruta, today);
      final board = ruta.board as RutaBoard;
      for (final cell in board.puzzle.solution.take(9)) {
        board.touch(cell);
      }
      final free = before.startFree(
        PuzzleGame.equilibrio,
        level: PuzzleLevel.dificil,
        random: math.Random(5),
      );
      free.board as EquilibrioBoard
        ..hint()
        ..hint();
      before.save();
      await written();

      final after = PuzzleSessions();
      await after.load();
      final again = after.daily(PuzzleGame.ruta, today);
      expect((again.board as RutaBoard).path, board.path);
      expect(again.unfinished, isTrue);
      final freeAgain = after.free(PuzzleGame.equilibrio)!;
      expect(freeAgain.level, PuzzleLevel.dificil);
      expect(freeAgain.daily, isFalse);
      expect(freeAgain.board.hints, 2);
      expect(
        (freeAgain.board as EquilibrioBoard).marks,
        (free.board as EquilibrioBoard).marks,
      );
      expect(after.free(PuzzleGame.ruta), isNull);
    });

    test('the clock goes on from where it was', () async {
      SharedPreferences.setMockInitialValues({});
      final before = PuzzleSessions();
      final session = before.daily(PuzzleGame.equilibrio, today);
      (session.board as EquilibrioBoard).hint();
      before.save();
      await written();
      final prefs = await SharedPreferences.getInstance();
      final data = jsonDecode(
        prefs.getString('pisto.games.sessions')!,
      ) as Map<String, dynamic>;
      (data['daily'] as Map)['equilibrio']['seconds'] = 95;
      await prefs.setString('pisto.games.sessions', jsonEncode(data));
      final after = PuzzleSessions();
      await after.load();
      final again = after.daily(PuzzleGame.equilibrio, today);
      expect(again.clock.seconds, 95);
      expect(again.clock.running, isFalse);
    });

    test('tomorrow brings a new one, not yesterday\'s half', () async {
      final before = PuzzleSessions();
      final board = before.daily(PuzzleGame.ruta, today).board as RutaBoard
        ..hint();
      before.save();
      await written();
      final after = PuzzleSessions();
      await after.load();
      final next = after.daily(
        PuzzleGame.ruta,
        today.add(const Duration(days: 1)),
      );
      expect(next.board.moved, isFalse);
      expect(
        (next.board as RutaBoard).puzzle.solution,
        isNot(board.puzzle.solution),
      );
    });

    test('what is being played wins over what was saved', () async {
      final before = PuzzleSessions();
      (before.daily(PuzzleGame.ruta, today).board as RutaBoard)
        ..hint()
        ..hint()
        ..hint();
      before.save();
      await written();
      final after = PuzzleSessions();
      final playing = after.daily(PuzzleGame.ruta, today);
      (playing.board as RutaBoard).hint();
      await after.load();
      expect(after.daily(PuzzleGame.ruta, today), same(playing));
      // Sin mover, en cambio, se pone la guardada.
      final idle = PuzzleSessions();
      final untouched = idle.daily(PuzzleGame.ruta, today);
      await idle.load();
      expect(idle.daily(PuzzleGame.ruta, today), isNot(same(untouched)));
      expect(idle.daily(PuzzleGame.ruta, today).board.hints, 3);
    });

    test('undoing everything does not forget the hints given', () async {
      final before = PuzzleSessions();
      (before.daily(PuzzleGame.ruta, today).board as RutaBoard)
        ..hint()
        ..undo();
      before.save();
      await written();
      final after = PuzzleSessions();
      await after.load();
      final again = after.daily(PuzzleGame.ruta, today);
      expect(again.board.hints, 1);
      expect(again.unfinished, isFalse);
    });

    test('damaged data starts over without breaking', () async {
      for (final raw in [
        'nada',
        '[]',
        '{"daily":{"ruta":{"day":"2026-12-13","board":{}}}}',
        '{"daily":3}',
      ]) {
        SharedPreferences.setMockInitialValues({'pisto.games.sessions': raw});
        final sessions = PuzzleSessions();
        await sessions.load();
        expect(sessions.daily(PuzzleGame.ruta, today).board.moved, isFalse);
        expect(sessions.free(PuzzleGame.ruta), isNull);
      }
    });

    test('winning one free keeps the other half-played', () async {
      final sessions = PuzzleSessions();
      final ruta = sessions.startFree(PuzzleGame.ruta);
      final equilibrio = sessions.startFree(PuzzleGame.equilibrio);
      (equilibrio.board as EquilibrioBoard).hint();
      while ((ruta.board as RutaBoard).hint() != null) {}
      final result = await sessions.win(ruta, today);
      expect(result.daily, isFalse);
      expect(sessions.free(PuzzleGame.ruta), isNull);
      expect(sessions.free(PuzzleGame.equilibrio), same(equilibrio));
      await written();
      final after = PuzzleSessions();
      await after.load();
      expect(after.free(PuzzleGame.equilibrio), isNotNull);
      expect(after.free(PuzzleGame.ruta), isNull);
    });

    test('a win is counted for the day the game is from', () async {
      final sessions = PuzzleSessions();
      final session = sessions.daily(PuzzleGame.ruta, today);
      while ((session.board as RutaBoard).hint() != null) {}
      session.clock.start();
      await sessions.win(session, DateTime(2026, 12, 14, 0, 3));
      expect(session.clock.running, isFalse);
      final store = GamesStore.instance;
      expect(store.solvedToday(PuzzleGame.ruta, today), isNotNull);
      expect(
        store.solvedToday(PuzzleGame.ruta, DateTime(2026, 12, 14)),
        isNull,
      );
      // El tablero resuelto se queda para la portada.
      expect(sessions.daily(PuzzleGame.ruta, today).board.solved, isTrue);
    });
  });
}
