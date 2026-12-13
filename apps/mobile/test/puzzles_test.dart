import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/games/equilibrio/equilibrio_puzzle.dart';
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
      expect(fresh.hint(), wrong);
      expect(fresh.hints, 1);
      // Con pistas suficientes se resuelve.
      while (fresh.hint() != null) {}
      expect(fresh.solved, isTrue);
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
      expect(board.hint(), 0);
      expect(board.path, puzzle.solution.take(2));
      expect(board.undo(), isTrue);
      expect(board.path, [one]);
    });
  });
}
