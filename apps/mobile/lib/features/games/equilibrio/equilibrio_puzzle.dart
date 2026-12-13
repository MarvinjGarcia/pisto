import 'dart:math' as math;

/// Lo que hay en una casilla de Equilibrio.
enum EquilibrioMark { empty, income, expense }

/// Un tablero de Equilibrio de 6 × 6: cada fila y cada columna lleva 3
/// ingresos y 3 gastos, y nunca hay tres iguales seguidos. [solution] es la
/// única forma de llenarlo a partir de [givens] (las casillas que vienen
/// puestas).
class EquilibrioPuzzle {
  EquilibrioPuzzle({required this.solution, required this.givens})
    : assert(solution.length == cells);

  static const size = 6, cells = size * size, perLine = size ~/ 2;

  /// `true` = ingreso, `false` = gasto; por filas.
  final List<bool> solution;
  final Set<int> givens;

  EquilibrioMark answer(int cell) =>
      solution[cell] ? EquilibrioMark.income : EquilibrioMark.expense;

  /// Arma un tablero lleno al azar y le quita casillas mientras se pueda
  /// resolver solo deduciendo (sin adivinar: así la solución es única y el
  /// juego es justo), hasta dejar [clues] o las que no se puedan quitar.
  factory EquilibrioPuzzle.generate(math.Random random, {int clues = 12}) {
    final full = _fill(random);
    final marks = [
      for (final value in full)
        value ? EquilibrioMark.income : EquilibrioMark.expense,
    ];
    final order = List.generate(cells, (i) => i)..shuffle(random);
    var left = cells;
    for (final cell in order) {
      if (left <= clues) break;
      final kept = marks[cell];
      marks[cell] = EquilibrioMark.empty;
      if (solvableByLogic(marks)) {
        left--;
      } else {
        marks[cell] = kept;
      }
    }
    return EquilibrioPuzzle(
      solution: full,
      givens: {
        for (var i = 0; i < cells; i++)
          if (marks[i] != EquilibrioMark.empty) i,
      },
    );
  }

  /// Un tablero lleno que cumple las reglas, al azar.
  static List<bool> _fill(math.Random random) {
    final marks = List.filled(cells, EquilibrioMark.empty);
    bool place(int cell) {
      if (cell == cells) return true;
      final options = [EquilibrioMark.income, EquilibrioMark.expense]
        ..shuffle(random);
      for (final mark in options) {
        marks[cell] = mark;
        if (_fits(marks, cell) && place(cell + 1)) return true;
      }
      marks[cell] = EquilibrioMark.empty;
      return false;
    }

    place(0);
    return [for (final mark in marks) mark == EquilibrioMark.income];
  }

  /// Si [marks] se termina con las deducciones de siempre, sin probar:
  /// dos iguales juntas llevan la contraria a cada lado; entre dos iguales va
  /// la contraria; una línea con 3 de algo se completa con lo otro.
  static bool solvableByLogic(List<EquilibrioMark> marks) {
    final board = [...marks];
    EquilibrioMark other(EquilibrioMark m) => m == EquilibrioMark.income
        ? EquilibrioMark.expense
        : EquilibrioMark.income;
    var changed = true;
    while (changed) {
      changed = false;
      void put(int cell, EquilibrioMark mark) {
        if (board[cell] == EquilibrioMark.empty) {
          board[cell] = mark;
          changed = true;
        }
      }

      for (final column in [false, true]) {
        for (var line = 0; line < size; line++) {
          int at(int k) => column ? k * size + line : line * size + k;
          for (var k = 0; k + 1 < size; k++) {
            final a = board[at(k)];
            if (a == EquilibrioMark.empty) continue;
            if (board[at(k + 1)] == a) {
              if (k > 0) put(at(k - 1), other(a));
              if (k + 2 < size) put(at(k + 2), other(a));
            }
            if (k + 2 < size && board[at(k + 2)] == a) {
              put(at(k + 1), other(a));
            }
          }
          var income = 0, expense = 0;
          for (var k = 0; k < size; k++) {
            if (board[at(k)] == EquilibrioMark.income) income++;
            if (board[at(k)] == EquilibrioMark.expense) expense++;
          }
          if (income == perLine || expense == perLine) {
            final fill = income == perLine
                ? EquilibrioMark.expense
                : EquilibrioMark.income;
            for (var k = 0; k < size; k++) {
              put(at(k), fill);
            }
          }
        }
      }
    }
    return !board.contains(EquilibrioMark.empty);
  }

  /// Cuántas formas hay de terminar [marks] (se detiene en [limit]).
  static int countSolutions(List<EquilibrioMark> marks, {int limit = 2}) {
    final board = [...marks];
    final empty = [
      for (var i = 0; i < cells; i++)
        if (board[i] == EquilibrioMark.empty) i,
    ];
    // Lo que ya viene puesto también tiene que cumplir.
    for (var i = 0; i < cells; i++) {
      if (board[i] != EquilibrioMark.empty && !_fits(board, i)) return 0;
    }
    var found = 0;
    void walk(int index) {
      if (found >= limit) return;
      if (index == empty.length) {
        found++;
        return;
      }
      final cell = empty[index];
      for (final mark in const [
        EquilibrioMark.income,
        EquilibrioMark.expense,
      ]) {
        board[cell] = mark;
        if (_fits(board, cell)) walk(index + 1);
        if (found >= limit) break;
      }
      board[cell] = EquilibrioMark.empty;
    }

    walk(0);
    return found;
  }

  /// Si la casilla [cell] no rompe ninguna regla con lo que la rodea.
  static bool _fits(List<EquilibrioMark> marks, int cell) {
    final row = cell ~/ size, col = cell % size;
    final mark = marks[cell];
    EquilibrioMark at(int r, int c) => r < 0 || r >= size || c < 0 || c >= size
        ? EquilibrioMark.empty
        : marks[r * size + c];
    // Nunca tres iguales seguidos, en la fila ni en la columna.
    for (final (dr, dc) in const [(0, 1), (1, 0)]) {
      for (var shift = -2; shift <= 0; shift++) {
        var same = 0;
        for (var k = 0; k < 3; k++) {
          if (at(row + (shift + k) * dr, col + (shift + k) * dc) == mark) {
            same++;
          }
        }
        if (same == 3) return false;
      }
    }
    // Ni más de tres de lo mismo en una línea.
    var inRow = 0, inCol = 0;
    for (var k = 0; k < size; k++) {
      if (at(row, k) == mark) inRow++;
      if (at(k, col) == mark) inCol++;
    }
    return inRow <= perLine && inCol <= perLine;
  }
}

/// Un problema que se ve en el tablero.
class EquilibrioIssue {
  const EquilibrioIssue(this.message, this.cells);
  final String message;
  final Set<int> cells;
}

/// La partida en curso: lo que la persona puso, con deshacer y pistas.
class EquilibrioBoard {
  EquilibrioBoard(this.puzzle)
    : marks = [
        for (var i = 0; i < EquilibrioPuzzle.cells; i++)
          puzzle.givens.contains(i) ? puzzle.answer(i) : EquilibrioMark.empty,
      ];

  final EquilibrioPuzzle puzzle;
  final List<EquilibrioMark> marks;
  final _history = <(int, EquilibrioMark)>[];

  /// Pistas usadas en esta partida.
  int hints = 0;

  static const size = EquilibrioPuzzle.size;

  bool get moved => _history.isNotEmpty;
  bool get canUndo => _history.isNotEmpty;

  bool isGiven(int cell) => puzzle.givens.contains(cell);

  /// Vacía → ingreso → gasto → vacía. Las casillas dadas no cambian.
  bool cycle(int cell) {
    if (isGiven(cell)) return false;
    final next = switch (marks[cell]) {
      EquilibrioMark.empty => EquilibrioMark.income,
      EquilibrioMark.income => EquilibrioMark.expense,
      EquilibrioMark.expense => EquilibrioMark.empty,
    };
    _set(cell, next);
    return true;
  }

  void _set(int cell, EquilibrioMark mark) {
    _history.add((cell, marks[cell]));
    marks[cell] = mark;
  }

  /// Devuelve la casilla que volvió a como estaba, o `null`.
  int? undo() {
    if (_history.isEmpty) return null;
    final (cell, mark) = _history.removeLast();
    marks[cell] = mark;
    return cell;
  }

  /// Corrige o llena una casilla con la respuesta. Primero arregla lo que
  /// esté mal; si nada lo está, llena la casilla vacía que más se deduce (la
  /// que tiene más vecinas puestas). Devuelve la casilla, o `null` si ya está
  /// resuelto.
  int? hint() {
    int? pick;
    for (var i = 0; i < EquilibrioPuzzle.cells; i++) {
      if (marks[i] != EquilibrioMark.empty && marks[i] != puzzle.answer(i)) {
        pick = i;
        break;
      }
    }
    if (pick == null) {
      var best = -1;
      for (var i = 0; i < EquilibrioPuzzle.cells; i++) {
        if (marks[i] != EquilibrioMark.empty) continue;
        final r = i ~/ size, c = i % size;
        var near = 0;
        for (var k = 0; k < size; k++) {
          if (marks[r * size + k] != EquilibrioMark.empty) near++;
          if (marks[k * size + c] != EquilibrioMark.empty) near++;
        }
        if (near > best) {
          best = near;
          pick = i;
        }
      }
    }
    if (pick == null) return null;
    hints++;
    _set(pick, puzzle.answer(pick));
    return pick;
  }

  /// Ingresos y gastos que lleva la fila (o la columna) [index].
  (int income, int expense) count(int index, {bool column = false}) {
    var income = 0, expense = 0;
    for (var k = 0; k < size; k++) {
      final mark = column ? marks[k * size + index] : marks[index * size + k];
      if (mark == EquilibrioMark.income) income++;
      if (mark == EquilibrioMark.expense) expense++;
    }
    return (income, expense);
  }

  /// Lo que hoy rompe una regla (el primero, para explicarlo) y todas las
  /// casillas en problemas.
  ({EquilibrioIssue? first, Set<int> cells}) issues() {
    final cells = <int>{};
    EquilibrioIssue? first;
    void note(String message, Iterable<int> where) {
      cells.addAll(where);
      first ??= EquilibrioIssue(message, where.toSet());
    }

    for (final column in [false, true]) {
      final kind = column ? 'columna' : 'fila';
      for (var line = 0; line < size; line++) {
        int at(int k) => column ? k * size + line : line * size + k;
        for (var k = 0; k + 2 < size; k++) {
          final mark = marks[at(k)];
          if (mark == EquilibrioMark.empty) continue;
          if (marks[at(k + 1)] == mark && marks[at(k + 2)] == mark) {
            final what = mark == EquilibrioMark.income ? 'ingresos' : 'gastos';
            note('Tres $what seguidos en la $kind ${line + 1}', [
              at(k),
              at(k + 1),
              at(k + 2),
            ]);
          }
        }
        final (income, expense) = count(line, column: column);
        for (final (n, mark, what) in [
          (income, EquilibrioMark.income, 'ingresos'),
          (expense, EquilibrioMark.expense, 'gastos'),
        ]) {
          if (n > EquilibrioPuzzle.perLine) {
            note('Más de 3 $what en la $kind ${line + 1}', [
              for (var k = 0; k < size; k++)
                if (marks[at(k)] == mark) at(k),
            ]);
          }
        }
      }
    }
    return (first: first, cells: cells);
  }

  bool get full => !marks.contains(EquilibrioMark.empty);

  /// Todo lleno y sin romper reglas (con solución única, es la solución).
  bool get solved => full && issues().cells.isEmpty;
}
