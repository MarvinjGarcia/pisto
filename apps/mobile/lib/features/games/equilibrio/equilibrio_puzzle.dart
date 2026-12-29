import 'dart:math' as math;

import '../puzzle.dart';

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

  /// Los tableros de las partidas libres: con más casillas dadas es más fácil;
  /// el difícil es, de varios, el que menos trae (siempre se puede deducir).
  factory EquilibrioPuzzle.level(math.Random random, PuzzleLevel level) {
    switch (level) {
      case PuzzleLevel.facil:
        return EquilibrioPuzzle.generate(random, clues: 18);
      case PuzzleLevel.normal:
        return EquilibrioPuzzle.generate(random);
      case PuzzleLevel.dificil:
        return [
          for (var i = 0; i < 8; i++)
            EquilibrioPuzzle.generate(random, clues: 0),
        ].reduce((a, b) => b.givens.length < a.givens.length ? b : a);
    }
  }

  static EquilibrioMark _other(EquilibrioMark mark) =>
      mark == EquilibrioMark.income
      ? EquilibrioMark.expense
      : EquilibrioMark.income;

  /// Las tres deducciones de siempre, sin probar: dos iguales juntas llevan la
  /// contraria a cada lado; entre dos iguales va la contraria; una línea con 3
  /// de algo se completa con lo otro. Llama a [found] con cada casilla vacía de
  /// [board] que alguna resuelve; mientras tanto se puede ir llenando.
  static void _deduce(
    List<EquilibrioMark> board,
    void Function(
      int cell,
      EquilibrioMark mark,
      EquilibrioReason Function() why,
    )
    found,
  ) {
    for (final column in [false, true]) {
      for (var line = 0; line < size; line++) {
        int at(int k) => column ? k * size + line : line * size + k;
        void put(
          int k,
          EquilibrioMark mark,
          EquilibrioRule rule,
          Set<int> because,
        ) {
          if (board[at(k)] != EquilibrioMark.empty) return;
          found(
            at(k),
            mark,
            () => EquilibrioReason(
              rule,
              column: column,
              line: line,
              because: because,
            ),
          );
        }

        for (var k = 0; k + 1 < size; k++) {
          final a = board[at(k)];
          if (a == EquilibrioMark.empty) continue;
          if (board[at(k + 1)] == a) {
            final pair = {at(k), at(k + 1)};
            if (k > 0) put(k - 1, _other(a), EquilibrioRule.pair, pair);
            if (k + 2 < size) put(k + 2, _other(a), EquilibrioRule.pair, pair);
          }
          if (k + 2 < size && board[at(k + 2)] == a) {
            put(k + 1, _other(a), EquilibrioRule.gap, {at(k), at(k + 2)});
          }
        }
        for (final mark in const [
          EquilibrioMark.income,
          EquilibrioMark.expense,
        ]) {
          var count = 0;
          for (var k = 0; k < size; k++) {
            if (board[at(k)] == mark) count++;
          }
          if (count != perLine) continue;
          final all = {for (var k = 0; k < size; k++) at(k)};
          for (var k = 0; k < size; k++) {
            put(k, _other(mark), EquilibrioRule.full, all);
          }
        }
      }
    }
  }

  /// Si [marks] se termina solo con las deducciones de siempre.
  static bool solvableByLogic(List<EquilibrioMark> marks) {
    final board = [...marks];
    var changed = true;
    while (changed) {
      changed = false;
      _deduce(board, (cell, mark, _) {
        board[cell] = mark;
        changed = true;
      });
    }
    return !board.contains(EquilibrioMark.empty);
  }

  /// Lo siguiente que se puede deducir en [marks] y por qué, o `null` si con lo
  /// que hay no se deduce nada.
  static (int cell, EquilibrioMark mark, EquilibrioReason why)? next(
    List<EquilibrioMark> marks,
  ) {
    (int, EquilibrioMark, EquilibrioReason)? first;
    _deduce(marks, (cell, mark, why) => first ??= (cell, mark, why()));
    return first;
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

/// Las reglas con que se deduce una casilla.
enum EquilibrioRule { pair, gap, full }

/// Por qué una casilla lleva lo que lleva: la regla, dónde y las monedas en que
/// se apoya.
class EquilibrioReason {
  const EquilibrioReason(
    this.rule, {
    required this.column,
    required this.line,
    required this.because,
  });
  final EquilibrioRule rule;
  final bool column;
  final int line;
  final Set<int> because;

  /// En una frase, para la casilla que lleva [mark].
  String describe(EquilibrioMark mark) {
    final where = '${column ? 'columna' : 'fila'} ${line + 1}';
    final income = mark == EquilibrioMark.income;
    final it = income ? 'un ingreso' : 'un gasto';
    final others = income ? 'gastos' : 'ingresos';
    return switch (rule) {
      EquilibrioRule.pair =>
        'En la $where hay dos $others juntos, así que al lado va $it.',
      EquilibrioRule.gap => 'Entre dos $others de la $where va $it.',
      EquilibrioRule.full =>
        'La $where ya tiene sus 3 $others, así que aquí va $it.',
    };
  }
}

/// Una pista: la casilla que llenó, por qué y las monedas en que se apoya.
class EquilibrioHint {
  const EquilibrioHint(this.cell, this.message, [this.because = const {}]);
  final int cell;
  final String message;
  final Set<int> because;
}

/// Un problema que se ve en el tablero.
class EquilibrioIssue {
  const EquilibrioIssue(this.message, this.cells);
  final String message;
  final Set<int> cells;
}

/// La partida en curso: lo que la persona puso, con deshacer y pistas.
class EquilibrioBoard extends PuzzleBoard {
  EquilibrioBoard(this.puzzle)
    : marks = [
        for (var i = 0; i < EquilibrioPuzzle.cells; i++)
          puzzle.givens.contains(i) ? puzzle.answer(i) : EquilibrioMark.empty,
      ];

  final EquilibrioPuzzle puzzle;
  final List<EquilibrioMark> marks;
  final _history = <(int, EquilibrioMark)>[];

  static const size = EquilibrioPuzzle.size;

  @override
  bool get moved => _history.isNotEmpty;
  @override
  bool get canUndo => _history.isNotEmpty;

  @override
  double get progress {
    final free = EquilibrioPuzzle.cells - puzzle.givens.length;
    final empty = marks.where((m) => m == EquilibrioMark.empty).length;
    return free == 0 ? 1 : (free - empty) / free;
  }

  static const _signs = {
    EquilibrioMark.empty: '.',
    EquilibrioMark.income: '+',
    EquilibrioMark.expense: '-',
  };

  @override
  Map<String, Object> toJson() => {
    'solution': [for (final value in puzzle.solution) value ? '+' : '-'].join(),
    'givens': puzzle.givens.toList(),
    'marks': [for (final mark in marks) _signs[mark]].join(),
    'undo': [
      for (final (cell, mark) in _history.skip(
        math.max(0, _history.length - keptUndos),
      ))
        [cell, mark.index],
    ],
    'hints': hints,
  };

  /// Lo contrario de [toJson]. Si algo no cuadra, lanza.
  factory EquilibrioBoard.fromJson(Map<String, dynamic> json) {
    const cells = EquilibrioPuzzle.cells;
    final solution = json['solution'] as String;
    final marks = json['marks'] as String;
    if (solution.length != cells || marks.length != cells) {
      throw const FormatException('Tablero incompleto');
    }
    final board = EquilibrioBoard(
      EquilibrioPuzzle(
        solution: [for (var i = 0; i < cells; i++) solution[i] == '+'],
        givens: {for (final cell in json['givens'] as List) cell as int},
      ),
    )..hints = json['hints'] as int;
    for (var i = 0; i < cells; i++) {
      if (board.isGiven(i)) continue;
      board.marks[i] = _signs.entries
          .firstWhere((e) => e.value == marks[i])
          .key;
    }
    for (final [cell as int, mark as int] in json['undo'] as List) {
      board._history.add((
        RangeError.checkValidIndex(cell, board.marks),
        EquilibrioMark.values[mark],
      ));
    }
    return board;
  }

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

  /// Corrige o llena una casilla y dice por qué. Primero arregla lo que esté
  /// mal; si nada lo está, llena una que ya se puede deducir con lo puesto.
  /// `null` si ya está resuelto.
  EquilibrioHint? hint() {
    final wrong = [
      for (var i = 0; i < EquilibrioPuzzle.cells; i++)
        if (marks[i] != EquilibrioMark.empty && marks[i] != puzzle.answer(i)) i,
    ].firstOrNull;
    if (wrong != null) {
      final income = puzzle.answer(wrong) == EquilibrioMark.income;
      return _give(
        wrong,
        income
            ? 'Ahí va un ingreso, no un gasto.'
            : 'Ahí va un gasto, no un ingreso.',
      );
    }
    if (EquilibrioPuzzle.next(marks) case (final cell, final mark, final why)
        when mark == puzzle.answer(cell)) {
      return _give(cell, why.describe(mark), why.because);
    }
    // Sin nada que deducir (no pasa en los tableros generados): la primera.
    final empty = marks.indexOf(EquilibrioMark.empty);
    if (empty < 0) return null;
    return _give(
      empty,
      puzzle.answer(empty) == EquilibrioMark.income
          ? 'Aquí va un ingreso.'
          : 'Aquí va un gasto.',
    );
  }

  EquilibrioHint _give(
    int cell,
    String message, [
    Set<int> because = const {},
  ]) {
    hints++;
    _set(cell, puzzle.answer(cell));
    return EquilibrioHint(cell, message, because);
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
  @override
  bool get solved => full && issues().cells.isEmpty;
}
