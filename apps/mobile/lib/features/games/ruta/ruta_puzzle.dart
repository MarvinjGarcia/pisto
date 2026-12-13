import 'dart:math' as math;

/// Un tablero de La ruta del pisto de 6 × 6: un solo trazo que pasa por todas
/// las casillas y recoge las monedas numeradas en orden, de la 1 a la última.
/// [solution] es un trazo que sirve (puede haber otros: cualquiera vale).
class RutaPuzzle {
  RutaPuzzle({required this.solution, required this.numbers})
    : assert(solution.length == cells);

  static const size = 6, cells = size * size;

  /// Las casillas en orden (por filas: fila × 6 + columna).
  final List<int> solution;

  /// Casilla → número de la moneda.
  final Map<int, int> numbers;

  int get last => numbers.length;

  static bool adjacent(int a, int b) {
    final dr = (a ~/ size - b ~/ size).abs();
    final dc = (a % size - b % size).abs();
    return dr + dc == 1;
  }

  static List<int> neighbors(int cell) {
    final r = cell ~/ size, c = cell % size;
    return [
      if (r > 0) cell - size,
      if (r < size - 1) cell + size,
      if (c > 0) cell - 1,
      if (c < size - 1) cell + 1,
    ];
  }

  /// Un trazo al azar (se parte de una serpiente y se «muerde» muchas veces,
  /// lo que da cualquier camino posible) y [coins] monedas repartidas en él,
  /// con la 1 al principio y la última al final.
  factory RutaPuzzle.generate(math.Random random, {int coins = 7}) {
    final path = <int>[
      for (var r = 0; r < size; r++)
        for (var c = 0; c < size; c++) r * size + (r.isEven ? c : size - 1 - c),
    ];
    for (var i = 0; i < 4000; i++) {
      _backbite(path, random);
    }
    // Con los extremos en las esquinas de siempre se nota la serpiente: el
    // azar ya los movió, pero se mezcla también el sentido.
    if (random.nextBool()) {
      final reversed = path.reversed.toList();
      path
        ..clear()
        ..addAll(reversed);
    }
    final marks = <int>{0, cells - 1};
    final gap = (cells - 1) / (coins - 1);
    for (var k = 1; k < coins - 1; k++) {
      var at = (k * gap).round() + random.nextInt(5) - 2;
      while (marks.contains(at) || at <= 0 || at >= cells - 1) {
        at = (at + 1) % (cells - 1);
        if (at == 0) at = 1;
      }
      marks.add(at);
    }
    final order = marks.toList()..sort();
    return RutaPuzzle(
      solution: path,
      numbers: {for (final (i, index) in order.indexed) path[index]: i + 1},
    );
  }

  /// Une un extremo con una casilla vecina y da vuelta el tramo de en medio.
  static void _backbite(List<int> path, math.Random random) {
    final fromEnd = random.nextBool();
    if (fromEnd) {
      final reversed = path.reversed.toList();
      path
        ..clear()
        ..addAll(reversed);
    }
    final head = path.first;
    final options = neighbors(head).where((n) => n != path[1]).toList();
    if (options.isNotEmpty) {
      final next = options[random.nextInt(options.length)];
      final at = path.indexOf(next);
      final front = path.sublist(0, at).reversed.toList();
      path.replaceRange(0, at, front);
    }
    if (fromEnd) {
      final reversed = path.reversed.toList();
      path
        ..clear()
        ..addAll(reversed);
    }
  }
}

/// Qué pasó al tocar o arrastrar sobre una casilla.
enum RutaMove { started, extended, backtracked, blocked, ignored }

/// La partida en curso: el trazo de la persona.
class RutaBoard {
  RutaBoard(this.puzzle);

  final RutaPuzzle puzzle;
  final path = <int>[];

  /// Pistas usadas en esta partida.
  int hints = 0;

  bool get moved => path.isNotEmpty;

  /// La moneda que toca recoger ahora.
  int get next {
    var collected = 0;
    for (final cell in path) {
      if (puzzle.numbers.containsKey(cell)) collected++;
    }
    return collected + 1;
  }

  bool get solved =>
      path.length == RutaPuzzle.cells &&
      puzzle.numbers[path.last] == puzzle.last;

  /// Si el trazo puede entrar a [cell] desde donde va.
  bool canEnter(int cell) {
    if (path.isEmpty) return puzzle.numbers[cell] == 1;
    if (path.contains(cell) || !RutaPuzzle.adjacent(path.last, cell)) {
      return false;
    }
    final number = puzzle.numbers[cell];
    if (number != null && number != next) return false;
    // La última moneda solo cierra el trazo cuando ya pasó por todo.
    if (number == puzzle.last && path.length != RutaPuzzle.cells - 1) {
      return false;
    }
    return true;
  }

  /// El dedo llega a [cell]: empieza, sigue, regresa (sobre el trazo, lo
  /// recorta hasta ahí) o no puede.
  RutaMove touch(int cell) {
    if (path.isNotEmpty && path.last == cell) return RutaMove.ignored;
    final at = path.indexOf(cell);
    if (at >= 0) {
      path.removeRange(at + 1, path.length);
      return RutaMove.backtracked;
    }
    if (!canEnter(cell)) return RutaMove.blocked;
    final first = path.isEmpty;
    path.add(cell);
    return first ? RutaMove.started : RutaMove.extended;
  }

  /// Quita la última casilla del trazo.
  bool undo() {
    if (path.isEmpty) return false;
    path.removeLast();
    return true;
  }

  /// Deja el trazo en lo que coincide con una solución y avanza una casilla.
  /// Devuelve cuántas casillas quitó (0 si el trazo iba bien).
  int? hint() {
    if (solved) return null;
    final solution = puzzle.solution;
    var same = 0;
    while (same < path.length &&
        same < solution.length &&
        path[same] == solution[same]) {
      same++;
    }
    final removed = path.length - same;
    path.removeRange(same, path.length);
    if (same < solution.length) path.add(solution[same]);
    hints++;
    return removed;
  }
}
