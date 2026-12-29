import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/games/equilibrio/equilibrio_puzzle.dart';
import 'package:money_manager/features/games/puzzle.dart';
import 'package:money_manager/features/games/puzzle_seed.dart';
import 'package:money_manager/features/games/ruta/ruta_puzzle.dart';

void main() {
  group('Equilibrio', () {
    test('every generated board has one solution that follows the rules', () {
      for (var seed = 0; seed < 25; seed++) {
        final puzzle = EquilibrioPuzzle.generate(math.Random(seed));
        final marks = [
          for (var i = 0; i < EquilibrioPuzzle.cells; i++)
            puzzle.givens.contains(i) ? puzzle.answer(i) : EquilibrioMark.empty,
        ];
        expect(EquilibrioPuzzle.countSolutions(marks), 1, reason: '$seed');
        expect(EquilibrioPuzzle.solvableByLogic(marks), isTrue);
        expect(puzzle.givens.length, inInclusiveRange(10, 20));
        final solved = EquilibrioBoard(puzzle);
        for (var i = 0; i < EquilibrioPuzzle.cells; i++) {
          solved.marks[i] = puzzle.answer(i);
        }
        expect(solved.solved, isTrue);
        for (var line = 0; line < 6; line++) {
          expect(solved.count(line), (3, 3));
          expect(solved.count(line, column: true), (3, 3));
        }
      }
    });

    test('the daily board is the same all day and changes tomorrow', () {
      List<bool> on(DateTime day) =>
          EquilibrioPuzzle.generate(dailyRandom('equilibrio', day)).solution;
      expect(on(DateTime(2026, 12, 13, 8)), on(DateTime(2026, 12, 13, 23)));
      expect(on(DateTime(2026, 12, 13)), isNot(on(DateTime(2026, 12, 14))));
    });

    test('taps cycle, givens stay, mistakes are explained, undo and hint', () {
      final puzzle = EquilibrioPuzzle.generate(math.Random(3));
      final board = EquilibrioBoard(puzzle);
      final given = puzzle.givens.first;
      expect(board.cycle(given), isFalse);
      final free = List.generate(
        36,
        (i) => i,
      ).where((i) => !puzzle.givens.contains(i)).first;
      board.cycle(free);
      expect(board.marks[free], EquilibrioMark.income);
      board.cycle(free);
      expect(board.marks[free], EquilibrioMark.expense);
      expect(board.undo(), free);
      expect(board.marks[free], EquilibrioMark.income);

      // Tres gastos seguidos en una fila sin casillas dadas en medio.
      final fresh = EquilibrioBoard(
        EquilibrioPuzzle(solution: puzzle.solution, givens: const {}),
      );
      for (final cell in [0, 1, 2]) {
        fresh.cycle(cell);
        fresh.cycle(cell);
      }
      final issue = fresh.issues();
      expect(issue.first?.message, 'Tres gastos seguidos en la fila 1');
      expect(issue.cells, {0, 1, 2});

      // La pista corrige primero lo que está mal.
      final wrong = [0, 1, 2].firstWhere((c) => puzzle.solution[c]);
      final hint = fresh.hint()!;
      expect(hint.cell, wrong);
      expect(hint.message, 'Ahí va un ingreso, no un gasto.');
      expect(fresh.hints, 1);
      // Con pistas suficientes se resuelve.
      while (fresh.hint() != null) {}
      expect(fresh.solved, isTrue);
    });

    test('three levels: more given is easier, and all are deducible', () {
      final given = {for (final level in PuzzleLevel.values) level: 0};
      for (var seed = 0; seed < 15; seed++) {
        for (final level in PuzzleLevel.values) {
          final puzzle = EquilibrioPuzzle.level(math.Random(seed), level);
          final board = EquilibrioBoard(puzzle);
          expect(EquilibrioPuzzle.solvableByLogic(board.marks), isTrue);
          expect(EquilibrioPuzzle.countSolutions(board.marks), 1);
          given[level] = given[level]! + puzzle.givens.length;
        }
      }
      expect(given[PuzzleLevel.facil], 18 * 15);
      expect(given[PuzzleLevel.normal], lessThan(14 * 15));
      expect(given[PuzzleLevel.dificil], lessThan(10 * 15));
    });

    test('a hint says the rule and the coins it leans on', () {
      const i = EquilibrioMark.income, e = EquilibrioMark.expense;
      List<EquilibrioMark> row(Map<int, EquilibrioMark> marks) => [
        for (var k = 0; k < 36; k++) marks[k] ?? EquilibrioMark.empty,
      ];
      List<Object> next(Map<int, EquilibrioMark> marks) {
        final (cell, mark, why) = EquilibrioPuzzle.next(row(marks))!;
        return [cell, why.describe(mark), why.because];
      }

      expect(next({7: i, 8: i}), [
        6,
        'En la fila 2 hay dos ingresos juntos, así que al lado va un gasto.',
        {7, 8},
      ]);
      expect(next({2: e, 14: e}), [
        8,
        'Entre dos gastos de la columna 3 va un ingreso.',
        {2, 14},
      ]);
      final [cell, message, _] = next({0: i, 1: e, 2: e, 3: i, 4: e});
      expect(cell, 5);
      expect(
        message,
        'La fila 1 ya tiene sus 3 gastos, así que aquí va un ingreso.',
      );
      expect(EquilibrioPuzzle.next(row({})), isNull);
    });

    test('every hint on a clean board can be seen on the board', () {
      for (final level in PuzzleLevel.values) {
        for (var seed = 0; seed < 8; seed++) {
          final board = EquilibrioBoard(
            EquilibrioPuzzle.level(math.Random(seed), level),
          );
          while (!board.solved) {
            final before = [...board.marks];
            final hint = board.hint()!;
            expect(hint.because, isNotEmpty, reason: '$level $seed');
            expect(before[hint.cell], EquilibrioMark.empty);
            expect(board.marks[hint.cell], board.puzzle.answer(hint.cell));
          }
        }
      }
    });

    test('a saved game comes back with its marks, undo and hints', () {
      final board = EquilibrioBoard(EquilibrioPuzzle.generate(math.Random(3)));
      final free = [
        for (var i = 0; i < 36; i++)
          if (!board.isGiven(i)) i,
      ];
      board
        ..cycle(free[0])
        ..cycle(free[1])
        ..cycle(free[1])
        ..hint();
      final again = EquilibrioBoard.fromJson(
        jsonDecode(jsonEncode(board.toJson())) as Map<String, dynamic>,
      );
      expect(again.puzzle.solution, board.puzzle.solution);
      expect(again.puzzle.givens, board.puzzle.givens);
      expect(again.marks, board.marks);
      expect(again.hints, 1);
      while (board.canUndo) {
        expect(again.undo(), board.undo());
        expect(again.marks, board.marks);
      }
      expect(again.canUndo, isFalse);
      expect(
        () => EquilibrioBoard.fromJson({...board.toJson(), 'marks': 'dañado'}),
        throwsA(anything),
      );
    });
  });

  group('La ruta del pisto', () {
    test(
      'every generated route covers the board and the coins go in order',
      () {
        for (var seed = 0; seed < 40; seed++) {
          final puzzle = RutaPuzzle.generate(math.Random(seed));
          expect(puzzle.solution.toSet().length, RutaPuzzle.cells);
          for (var i = 1; i < puzzle.solution.length; i++) {
            expect(
              RutaPuzzle.adjacent(puzzle.solution[i - 1], puzzle.solution[i]),
              isTrue,
            );
          }
          expect(puzzle.numbers[puzzle.solution.first], 1);
          expect(puzzle.numbers[puzzle.solution.last], puzzle.last);
          expect(puzzle.last, 7);
          final positions = [
            for (var n = 1; n <= puzzle.last; n++)
              puzzle.solution.indexOf(
                puzzle.numbers.entries.firstWhere((e) => e.value == n).key,
              ),
          ];
          expect(positions, [...positions]..sort());
          // Siguiendo la solución, el tablero queda resuelto.
          final board = RutaBoard(puzzle);
          for (final cell in puzzle.solution) {
            expect(board.touch(cell), isNot(RutaMove.blocked));
          }
          expect(board.solved, isTrue);
        }
      },
    );

    test('routes look different: not always the same snake', () {
      final starts = {
        for (var seed = 0; seed < 20; seed++)
          RutaPuzzle.generate(math.Random(seed)).solution.first,
      };
      expect(starts.length, greaterThan(5));
    });

    test('starts on 1, blocks skipping coins, goes back by dragging back', () {
      final puzzle = RutaPuzzle.generate(math.Random(7));
      final board = RutaBoard(puzzle);
      final one = puzzle.solution.first;
      final other = puzzle.solution[1];
      expect(board.touch(other), RutaMove.blocked);
      expect(board.touch(one), RutaMove.started);
      expect(board.touch(other), RutaMove.extended);
      expect(board.touch(puzzle.solution[2]), RutaMove.extended);
      expect(board.touch(other), RutaMove.backtracked);
      expect(board.path, [one, other]);
      // Una moneda que no toca todavía no deja entrar.
      final three = puzzle.numbers.entries.firstWhere((e) => e.value == 3).key;
      board
        ..path.clear()
        ..path.addAll([one]);
      final near = RutaPuzzle.neighbors(three).first;
      board.path
        ..clear()
        ..add(near);
      expect(board.canEnter(three), isFalse);
      // La pista recorta lo que no sirve y avanza una.
      board.path
        ..clear()
        ..addAll([one]);
      expect(board.hint()?.removed, 0);
      expect(board.path, puzzle.solution.take(2));
      expect(board.undo(), isTrue);
      expect(board.path, [one]);
    });

    test('going back over the trail is undone in one go', () {
      final puzzle = RutaPuzzle.generate(math.Random(7));
      final board = RutaBoard(puzzle);
      for (final cell in puzzle.solution.take(30)) {
        board.touch(cell);
      }
      // Un toque lo deja en 3; arrastrar hacia atrás son varios recortes.
      board.touch(puzzle.solution[2]);
      expect(board.path, hasLength(3));
      expect(board.undo(), isTrue);
      expect(board.path, puzzle.solution.take(30));
      for (final at in [28, 27, 26, 10]) {
        board.touch(puzzle.solution[at]);
      }
      expect(board.path, hasLength(11));
      expect(board.undo(), isTrue);
      expect(board.path, puzzle.solution.take(30));
      // Y lo de antes se sigue deshaciendo casilla por casilla.
      expect(board.undo(), isTrue);
      expect(board.path, puzzle.solution.take(29));
    });

    test('it says why it does not go on', () {
      final puzzle = RutaPuzzle.generate(math.Random(7));
      final board = RutaBoard(puzzle);
      int coin(int n) =>
          puzzle.numbers.entries.firstWhere((e) => e.value == n).key;
      expect(board.refusal(puzzle.solution[1]), 'Empieza en la moneda 1.');
      board.touch(puzzle.solution.first);
      expect(board.refusal(coin(4)), 'Primero va la moneda 2.');
      final far = List.generate(36, (i) => i).firstWhere(
        (i) =>
            !puzzle.numbers.containsKey(i) &&
            !RutaPuzzle.adjacent(puzzle.solution.first, i),
      );
      expect(board.refusal(far), 'Sigue por una casilla pegada a la alcancía.');
      // Con las seis primeras, la última espera a que se pase por todo.
      final at = puzzle.solution.indexOf(coin(6));
      for (final cell in puzzle.solution.take(at + 1).skip(1)) {
        board.touch(cell);
      }
      final missing = 36 - 1 - (at + 1);
      expect(
        board.refusal(coin(7)),
        missing == 1
            ? 'La 7 va al final: falta 1 casilla.'
            : 'La 7 va al final: faltan $missing casillas.',
      );
    });

    /// Un trazo cualquiera que cumple las reglas, sin mirar la solución.
    RutaBoard wander(int seed) {
      final random = math.Random(seed);
      final puzzle = RutaPuzzle.generate(random);
      final board = RutaBoard(puzzle)..touch(puzzle.solution.first);
      final length = 4 + random.nextInt(18);
      while (board.path.length < length) {
        final ways = [
          for (final n in RutaPuzzle.neighbors(board.path.last))
            if (board.canEnter(n)) n,
        ];
        if (ways.isEmpty) break;
        board.touch(ways[random.nextInt(ways.length)]);
      }
      return board;
    }

    test('a hint keeps every route that can still be finished and cuts the '
        'rest only as far as needed', () {
      var kept = 0, cut = 0;
      for (var seed = 0; seed < 150; seed++) {
        final board = wander(seed);
        if (board.solved) continue;
        final before = [...board.path];
        final alive = board.puzzle.finish(before) != null;
        final hint = board.hint()!;
        final keep = before.length - hint.removed;
        expect(board.path, hasLength(keep + 1), reason: '$seed');
        expect(board.path.take(keep), before.take(keep));
        if (alive) {
          kept++;
          expect(hint.removed, 0, reason: '$seed');
          expect(hint.message, 'Vas bien, sigue por aquí.');
        } else {
          cut++;
          expect(hint.removed, greaterThan(0), reason: '$seed');
          expect(hint.message, startsWith('Por ahí ya no se podía terminar'));
          // Con una casilla más de las que dejó ya no había salida.
          expect(board.puzzle.finish(before.sublist(0, keep + 1)), isNull);
        }
        // Lo que dejó siempre se puede terminar, y deshacer lo devuelve.
        expect(board.puzzle.finish(board.path), isNotNull, reason: '$seed');
        board.undo();
        expect(board.path, before);
      }
      expect(kept, greaterThan(10));
      expect(cut, greaterThan(10));
    });

    test('hints alone finish the board from any point', () {
      for (var seed = 0; seed < 20; seed++) {
        final board = wander(seed);
        while (board.hint() != null) {}
        expect(board.solved, isTrue, reason: '$seed');
      }
    });

    test('a saved game comes back with its trail, undo and hints', () {
      final board = wander(4);
      board.touch(board.path[2]);
      board.hint();
      final again = RutaBoard.fromJson(
        jsonDecode(jsonEncode(board.toJson())) as Map<String, dynamic>,
      );
      expect(again.puzzle.solution, board.puzzle.solution);
      expect(again.puzzle.numbers, board.puzzle.numbers);
      expect(again.path, board.path);
      expect(again.hints, 1);
      while (board.canUndo) {
        expect(again.undo(), board.undo());
        expect(again.path, board.path);
      }
      expect(again.canUndo, isFalse);
    });

    test('a damaged game is refused instead of loading half of it', () {
      final good = wander(4).toJson();
      for (final bad in <Map<String, Object>>[
        {
          'path': [35, 0],
          'undo': <Object>[],
        },
        {
          'solution': [1, 2, 3],
        },
        {
          'undo': [
            [2, 1],
            [30, 0, 4],
          ],
        },
      ]) {
        expect(
          () => RutaBoard.fromJson(
            jsonDecode(jsonEncode({...good, ...bad})) as Map<String, dynamic>,
          ),
          throwsA(anything),
          reason: '$bad',
        );
      }
    });
  });
}
