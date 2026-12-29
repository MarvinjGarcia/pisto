import 'dart:math' as math;

import '../puzzle.dart';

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

  static final List<List<int>> _neighbors = [
    for (var cell = 0; cell < cells; cell++)
      [
        if (cell ~/ size > 0) cell - size,
        if (cell ~/ size < size - 1) cell + size,
        if (cell % size > 0) cell - 1,
        if (cell % size < size - 1) cell + 1,
      ],
  ];

  /// Las casillas de al lado: arriba, abajo, izquierda y derecha.
  static List<int> neighbors(int cell) => _neighbors[cell];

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

  /// Un trazo completo que empieza por [start], o `null` si desde ahí ya no se
  /// puede terminar. Busca hasta [budget] pasos: si no le alcanzan, también es
  /// `null`.
  List<int>? finish(List<int> start, {int budget = 60000}) {
    final path = [...start];
    final used = List.filled(cells, false);
    var next = 1, left = budget;
    for (final cell in path) {
      used[cell] = true;
      if (numbers.containsKey(cell)) next++;
    }

    // Lo que falta se tiene que poder recorrer: todo unido a la punta y sin
    // callejones (a cada casilla se entra y se sale; de la última, no).
    bool open() {
      final free = cells - path.length;
      final seen = <int>{}, queue = [path.last];
      while (queue.isNotEmpty) {
        for (final n in neighbors(queue.removeLast())) {
          if (!used[n] && seen.add(n)) queue.add(n);
        }
      }
      if (seen.length != free) return false;
      for (final cell in seen) {
        var ways = 0;
        for (final n in neighbors(cell)) {
          if (!used[n] || n == path.last) ways++;
        }
        if (ways < (numbers[cell] == last ? 1 : 2)) return false;
      }
      return true;
    }

    bool go() {
      if (path.length == cells) return true;
      if (left-- <= 0 || !open()) return false;
      for (final cell in neighbors(path.last)) {
        if (used[cell]) continue;
        final number = numbers[cell];
        if (number != null && number != next) continue;
        if (number == last && path.length != cells - 1) continue;
        used[cell] = true;
        path.add(cell);
        if (number != null) next++;
        if (go()) return true;
        if (number != null) next--;
        path.removeLast();
        used[cell] = false;
      }
      return false;
    }

    return go() ? path : null;
  }
}

/// Qué pasó al tocar o arrastrar sobre una casilla.
enum RutaMove { started, extended, backtracked, blocked, ignored }

/// Una pista: cuántas casillas quitó (0 si el trazo iba bien) y qué dice.
class RutaHint {
  const RutaHint(this.removed, this.message);
  final int removed;
  final String message;
}

/// Una jugada, para deshacerla: el trazo se quedó en las primeras [kept]
/// casillas, perdió [tail] y, si [grew], ganó una.
class _RutaStep {
  _RutaStep(this.kept, this.tail, {required this.grew});
  int kept;
  List<int> tail;
  final bool grew;
}

/// La partida en curso: el trazo de la persona.
class RutaBoard extends PuzzleBoard {
  RutaBoard(this.puzzle);

  final RutaPuzzle puzzle;
  final path = <int>[];
  final _history = <_RutaStep>[];

  /// El último trazo completo que se encontró: mientras el de la persona vaya
  /// por él, no hay que volver a buscar.
  List<int>? _route;

  @override
  bool get moved => path.isNotEmpty;
  @override
  bool get canUndo => _history.isNotEmpty;
  @override
  double get progress => path.length / RutaPuzzle.cells;

  @override
  Map<String, Object> toJson() => {
    'solution': puzzle.solution,
    'coins': [
      for (var n = 1; n <= puzzle.last; n++)
        puzzle.numbers.entries.firstWhere((e) => e.value == n).key,
    ],
    'path': path,
    'undo': [
      for (final step in _history.skip(
        math.max(0, _history.length - keptUndos),
      ))
        [step.kept, step.grew ? 1 : 0, ...step.tail],
    ],
    'hints': hints,
  };

  /// Lo contrario de [toJson]. Si algo no cuadra, lanza.
  factory RutaBoard.fromJson(Map<String, dynamic> json) {
    List<int> cells(Object? list) => [
      for (final cell in list as List)
        RangeError.checkValueInInterval(cell as int, 0, RutaPuzzle.cells - 1),
    ];
    final solution = cells(json['solution']), coins = cells(json['coins']);
    if (solution.toSet().length != RutaPuzzle.cells || coins.length < 2) {
      throw const FormatException('Tablero incompleto');
    }
    final board = RutaBoard(
      RutaPuzzle(
        solution: solution,
        numbers: {for (final (i, cell) in coins.indexed) cell: i + 1},
      ),
    )..hints = json['hints'] as int;
    // Se vuelve a trazar con las reglas: así nunca queda un trazo imposible.
    for (final cell in cells(json['path'])) {
      if (!board.canEnter(cell)) throw const FormatException('Trazo imposible');
      board.path.add(cell);
    }
    for (final [kept as int, grew as int, ...tail] in json['undo'] as List) {
      board._history.add(_RutaStep(kept, cells(tail), grew: grew == 1));
    }
    // Deshacer desde aquí hacia atrás tiene que cuadrar en cada jugada.
    var length = board.path.length;
    for (final step in board._history.reversed) {
      if (length != step.kept + (step.grew ? 1 : 0)) {
        throw const FormatException('Jugadas que no cuadran');
      }
      length = step.kept + step.tail.length;
    }
    return board;
  }

  /// La moneda que toca recoger ahora.
  int get next {
    var collected = 0;
    for (final cell in path) {
      if (puzzle.numbers.containsKey(cell)) collected++;
    }
    return collected + 1;
  }

  @override
  bool get solved =>
      path.length == RutaPuzzle.cells &&
      puzzle.numbers[path.last] == puzzle.last;

  /// Si el trazo puede entrar a [cell] desde donde va.
  bool canEnter(int cell) => refusal(cell) == null;

  /// Por qué el trazo no puede entrar a [cell], o `null` si sí puede.
  String? refusal(int cell) {
    final number = puzzle.numbers[cell];
    if (path.isEmpty) return number == 1 ? null : 'Empieza en la moneda 1.';
    // La última moneda solo cierra el trazo cuando ya pasó por todo.
    final missing = RutaPuzzle.cells - 1 - path.length;
    if (number == puzzle.last && next == number && missing > 0) {
      return 'La $number va al final: '
          '${missing == 1 ? 'falta 1 casilla' : 'faltan $missing casillas'}.';
    }
    if (number != null && !path.contains(cell) && number != next) {
      return 'Primero va la moneda $next.';
    }
    if (path.contains(cell) || !RutaPuzzle.adjacent(path.last, cell)) {
      return 'Sigue por una casilla pegada a la alcancía.';
    }
    return null;
  }

  /// Si el trazo puede seguir por todas las casillas de [line], en orden.
  bool canFollow(List<int> line) {
    final trial = RutaBoard(puzzle)..path.addAll(path);
    return line.every((cell) => trial.touch(cell) == RutaMove.extended);
  }

  /// El dedo llega a [cell]: empieza, sigue, regresa (sobre el trazo, lo
  /// recorta hasta ahí) o no puede.
  RutaMove touch(int cell) {
    if (path.isNotEmpty && path.last == cell) return RutaMove.ignored;
    final at = path.indexOf(cell);
    if (at >= 0) {
      _cut(at + 1);
      return RutaMove.backtracked;
    }
    if (!canEnter(cell)) return RutaMove.blocked;
    final first = path.isEmpty;
    _history.add(_RutaStep(path.length, const [], grew: true));
    path.add(cell);
    return first ? RutaMove.started : RutaMove.extended;
  }

  /// Deja el trazo en sus primeras [keep] casillas. Regresar arrastrando son
  /// muchos recortes seguidos: cuentan como uno, para deshacerlos juntos.
  void _cut(int keep) {
    final tail = path.sublist(keep);
    path.length = keep;
    final before = _history.lastOrNull;
    if (before != null && !before.grew) {
      before
        ..tail = [...tail, ...before.tail]
        ..kept = keep;
    } else {
      _history.add(_RutaStep(keep, tail, grew: false));
    }
  }

  /// Deshace la última jugada: quita la casilla que se puso o devuelve lo que se
  /// recortó.
  bool undo() {
    if (_history.isEmpty) return false;
    final step = _history.removeLast();
    path
      ..length = step.kept
      ..addAll(step.tail);
    return true;
  }

  /// Si el trazo todavía se puede terminar lo respeta y avanza una casilla; si
  /// no, lo recorta hasta donde sí se podía y avanza desde ahí.
  RutaHint? hint() {
    if (solved) return null;
    final (keep, route) = _wayOut();
    final removed = path.length - keep;
    _history.add(_RutaStep(keep, path.sublist(keep), grew: true));
    path
      ..length = keep
      ..add(route[keep]);
    _route = route;
    hints++;
    return RutaHint(
      removed,
      keep == 0 && removed == 0
          ? 'Se empieza en la moneda 1.'
          : removed == 0
          ? 'Vas bien, sigue por aquí.'
          : 'Por ahí ya no se podía terminar, así que quité '
                '${removed == 1 ? '1 casilla' : '$removed casillas'}.',
    );
  }

  /// Hasta dónde sirve el trazo y un camino completo desde ahí.
  (int, List<int>) _wayOut() {
    for (final known in [?_route, puzzle.solution]) {
      if (_shared(known) == path.length) return (path.length, known);
    }
    // Lo que se comparte con la solución siempre sirve; lo demás, se busca. Si
    // hasta un punto se puede terminar, hasta cualquiera anterior también.
    var good = _shared(puzzle.solution);
    var route = puzzle.solution;
    var bad = path.length + 1;
    while (bad - good > 1) {
      final middle = bad == path.length + 1 ? path.length : (good + bad) ~/ 2;
      final found = puzzle.finish(path.sublist(0, middle));
      if (found == null) {
        bad = middle;
      } else {
        good = middle;
        route = found;
      }
    }
    return (good, route);
  }

  int _shared(List<int> route) {
    var same = 0;
    while (same < path.length && path[same] == route[same]) {
      same++;
    }
    return same;
  }
}
