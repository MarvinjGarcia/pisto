import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/motion/haptics.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/semantic_colors.dart';
import '../game_widgets.dart';
import '../puzzle_board_view.dart';
import 'ruta_puzzle.dart';

/// El tablero de La ruta del pisto. Se arrastra el dedo desde la moneda 1: el
/// trazo dorado crece de casilla en casilla con la alcancía en la punta, las
/// monedas se encienden al recogerlas y una que no toca se niega con un
/// meneo y dice por qué. Volver sobre el trazo lo recorta. Al completar, un
/// brillo recorre el camino de principio a fin.
///
/// Con un lector de pantalla cada casilla se oye y se toca por separado.
class RutaBoardView extends PuzzleBoardView {
  const RutaBoardView({
    super.key,
    required this.board,
    required super.onChanged,
    required super.onWon,
    required super.onCelebrated,
    super.compact,
  });

  final RutaBoard board;

  @override
  State<RutaBoardView> createState() => RutaBoardViewState();
}

class RutaBoardViewState extends PuzzleBoardViewState<RutaBoardView>
    with TickerProviderStateMixin {
  /// El tramo nuevo del trazo, creciendo (0 → 1).
  late final _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    value: 1,
  );
  late final _deny = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  late final _invite = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  int? _denied;

  /// Por qué no se pudo entrar a [_denied], hasta la siguiente jugada.
  String? _refusal;

  /// Lo que dijo la última pista, hasta la siguiente jugada.
  String? _hint;
  int? _from;
  int? _lastCell;

  /// El dedo que dibuja; un segundo dedo no cuenta.
  int? _finger;

  void _lift(int pointer) {
    if (pointer != _finger) return;
    _finger = null;
    _lastCell = null;
  }

  bool _won = false;

  RutaBoard get _board => widget.board;

  @override
  void initState() {
    super.initState();
    _shine.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onCelebrated();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_board.moved && !reduceMotion(context)) {
        _invite.forward(from: 0);
      }
    });
  }

  @override
  void didUpdateWidget(covariant RutaBoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Otro tablero (una partida nueva): de cero, sin el brillo de la anterior.
    if (oldWidget.board != widget.board) {
      _shine.reset();
      _won = false;
      _from = null;
      _denied = null;
      _refusal = null;
      _hint = null;
      _lastCell = null;
      _finger = null;
      _grow.value = 1;
      if (!_board.moved && !reduceMotion(context)) _invite.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    _deny.dispose();
    _shine.dispose();
    _invite.dispose();
    super.dispose();
  }

  @override
  void undo() {
    if (_won || !_board.undo()) return;
    _from = null;
    _grow.value = 1;
    _after();
  }

  @override
  void hint() {
    if (_won) return;
    final hint = _board.hint();
    if (hint == null) return;
    Haptics.snap();
    _from = _board.path.length > 1 ? _board.path[_board.path.length - 2] : null;
    _animateGrow();
    _after(hint: hint.message);
  }

  void _animateGrow() {
    if (reduceMotion(context)) {
      _grow.value = 1;
    } else {
      _grow.forward(from: 0);
    }
  }

  /// El dedo está sobre [cell]: si salta casillas en línea recta, se recorre
  /// una por una. Si fue un toque ([tapped]) y no se puede, siempre dice por qué;
  /// arrastrando, solo en las monedas: el dedo roza muchas casillas al pasar.
  void _reach(int cell, {bool tapped = false}) {
    if (_won) return;
    final path = _board.path;
    if (path.isNotEmpty && path.last != cell && !path.contains(cell)) {
      final last = path.last;
      final (r0, c0) = (last ~/ RutaPuzzle.size, last % RutaPuzzle.size);
      final (r1, c1) = (cell ~/ RutaPuzzle.size, cell % RutaPuzzle.size);
      if ((r0 == r1 || c0 == c1) && !RutaPuzzle.adjacent(last, cell)) {
        final steps = math.max((r1 - r0).abs(), (c1 - c0).abs());
        final line = [
          for (var k = 1; k <= steps; k++)
            (r0 + (r1 - r0).sign * k) * RutaPuzzle.size +
                c0 +
                (c1 - c0).sign * k,
        ];
        // Un toque llega o no llega: no deja el trazo a medio camino.
        if (tapped && !_board.canFollow(line)) return _refuse(cell);
        for (final next in line) {
          if (!_step(next, tapped: tapped)) return;
        }
        return;
      }
    }
    _step(cell, tapped: tapped);
  }

  bool _step(int cell, {required bool tapped}) {
    final before = _board.path.isEmpty ? null : _board.path.last;
    final collected = _board.next;
    final move = _board.touch(cell);
    switch (move) {
      case RutaMove.ignored:
        return true;
      case RutaMove.blocked:
        final coin = _board.puzzle.numbers.containsKey(cell);
        if (coin || tapped) _refuse(cell);
        return false;
      case RutaMove.backtracked:
        Haptics.selection();
        _from = null;
        _grow.value = 1;
        _after();
        return true;
      case RutaMove.started:
      case RutaMove.extended:
        _from = before;
        if (_board.next > collected) {
          Haptics.snap();
        } else {
          Haptics.selection();
        }
        _animateGrow();
        _after();
        return true;
    }
  }

  /// «Ahí no»: la casilla se menea y se dice por qué.
  void _refuse(int cell) {
    if (_denied == cell && _deny.isAnimating) return;
    Haptics.snap();
    setState(() {
      _denied = cell;
      _refusal = _board.refusal(cell);
    });
    if (reduceMotion(context)) {
      _deny.value = 1;
    } else {
      _deny.forward(from: 0);
    }
  }

  void _after({String? hint}) {
    setState(() {
      _hint = hint;
      _refusal = null;
    });
    widget.onChanged();
    if (_board.solved && !_won) {
      _won = true;
      Haptics.saved();
      widget.onWon();
      _shine.duration = motionDuration(
        context,
        const Duration(milliseconds: 1700),
      );
      if (_shine.duration == Duration.zero) {
        widget.onCelebrated();
      } else {
        _shine.forward(from: 0);
      }
    }
  }

  int? _cellAt(Offset local, double cell, double gap) {
    final step = cell + gap;
    final c = (local.dx / step).floor(), r = (local.dy / step).floor();
    if (r < 0 || c < 0 || r >= RutaPuzzle.size || c >= RutaPuzzle.size) {
      return null;
    }
    // Lejos del centro (en el hueco o la orilla) no cuenta: así el trazo no
    // se va de lado al pasar en diagonal.
    final center = Offset(c * step + cell / 2, r * step + cell / 2);
    if ((local - center).distance > cell * .62) return null;
    return r * RutaPuzzle.size + c;
  }

  void _pointer(Offset local, double cell, double gap, {bool tapped = false}) {
    final hit = _cellAt(local, cell, gap);
    if (hit == null || hit == _lastCell) return;
    _lastCell = hit;
    _reach(hit, tapped: tapped);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = widget.compact;
    final count = _board.path.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GameCard(
          padding: EdgeInsets.all(compact ? 10 : 14),
          child: LayoutBuilder(
            builder: (context, box) {
              const size = RutaPuzzle.size;
              final gap = compact ? 4.0 : 5.0;
              final cell = math.min(
                (box.maxWidth - gap * (size - 1)) / size,
                compact ? 46.0 : 54.0,
              );
              final side = cell * size + gap * (size - 1);
              return Center(
                child: Semantics(
                  container: true,
                  explicitChildNodes: true,
                  label:
                      'Tablero de 6 por 6. Llevas $count de 36 casillas; '
                      'sigue la moneda ${math.min(_board.next, _board.puzzle.last)}.',
                  // El tablero se queda con el dedo desde que toca: arrastrar
                  // hacia arriba o abajo dibuja, no desplaza la pantalla.
                  child: RawGestureDetector(
                    behavior: HitTestBehavior.opaque,
                    gestures: {
                      EagerGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            EagerGestureRecognizer
                          >(EagerGestureRecognizer.new, (_) {}),
                    },
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) {
                        if (_finger != null) return;
                        _finger = e.pointer;
                        _lastCell = null;
                        _pointer(e.localPosition, cell, gap, tapped: true);
                      },
                      onPointerMove: (e) {
                        if (e.pointer == _finger) {
                          _pointer(e.localPosition, cell, gap);
                        }
                      },
                      onPointerUp: (e) => _lift(e.pointer),
                      onPointerCancel: (e) => _lift(e.pointer),
                      child: SizedBox.square(
                        dimension: side,
                        child: AnimatedBuilder(
                          animation: Listenable.merge([
                            _grow,
                            _deny,
                            _shine,
                            _invite,
                          ]),
                          builder: (context, _) =>
                              _layers(context, cell, gap, side),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        SizedBox(height: compact ? 8 : 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            height: 8,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(color: scheme.surfaceContainerHighest),
                ),
                AnimatedFractionallySizedBox(
                  duration: motionDuration(context, PistoMotion.fast),
                  curve: Curves.easeOut,
                  widthFactor: count / RutaPuzzle.cells,
                  heightFactor: 1,
                  child: ColoredBox(color: scheme.primary),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        switch ((_refusal, _hint)) {
          (final refusal?, _) => GameMessage(
            refusal,
            tone: GameTone.error,
            compact: compact,
          ),
          (_, final hint?) => GameMessage(
            hint,
            tone: GameTone.hint,
            compact: compact,
          ),
          _ => GameMessage(
            _won
                ? '¡Todas las casillas y todas las monedas!'
                : count == 0
                ? 'Empieza en la moneda 1 y arrastra el dedo.'
                : '$count de 36 casillas · sigue la moneda '
                      '${math.min(_board.next, _board.puzzle.last)}',
            compact: compact,
          ),
        },
      ],
    );
  }

  /// Lo que se oye de una casilla.
  String _describe(int cell, int? order) {
    final number = _board.puzzle.numbers[cell];
    final what = number == null ? 'vacía' : 'moneda $number';
    return 'Fila ${cell ~/ RutaPuzzle.size + 1}, '
        'columna ${cell % RutaPuzzle.size + 1}: '
        '${order == null
            ? what
            : order == _board.path.length - 1
            ? '${number == null ? '' : '$what, '}aquí va el trazo'
            : '${number == null ? '' : '$what, '}paso ${order + 1} del trazo'}';
  }

  Widget _layers(BuildContext context, double cell, double gap, double side) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final path = _board.path;
    final step = cell + gap;
    Offset center(int i) => Offset(
      (i % RutaPuzzle.size) * step + cell / 2,
      (i ~/ RutaPuzzle.size) * step + cell / 2,
    );
    final order = {for (final (k, c) in path.indexed) c: k};
    // La punta: del centro anterior al nuevo, mientras crece.
    Offset? head;
    if (path.isNotEmpty) {
      final to = center(path.last);
      final from = _from == null ? to : center(_from!);
      head = Offset.lerp(from, to, Curves.easeOut.transform(_grow.value));
    }
    final shine = _won ? _shine.value : null;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < RutaPuzzle.cells; i++)
          Positioned(
            left: (i % RutaPuzzle.size) * step,
            top: (i ~/ RutaPuzzle.size) * step,
            width: cell,
            height: cell,
            child: Semantics(
              container: true,
              button: true,
              label: _describe(i, order[i]),
              onTap: () => _reach(i, tapped: true),
              child: _Tile(
                shake:
                    _denied == i &&
                        _deny.isAnimating &&
                        !_board.puzzle.numbers.containsKey(i)
                    ? _deny.value
                    : null,
                negative: colors.negative,
                lit: order.containsKey(i),
                pop: shine == null
                    ? 0
                    : _popAt(shine, (order[i] ?? 0) / RutaPuzzle.cells),
                won: _won,
                radius: cell * .26,
              ),
            ),
          ),
        Positioned.fill(
          child: CustomPaint(
            painter: _TrailPainter(
              points: [
                for (final c in path.take(math.max(0, path.length - 1)))
                  center(c),
                ?head,
              ],
              color: scheme.primary,
              shine: shine,
              width: cell * .34,
            ),
          ),
        ),
        for (final MapEntry(key: cell_, value: number)
            in _board.puzzle.numbers.entries)
          Positioned(
            left: (cell_ % RutaPuzzle.size) * step + cell * .14,
            top: (cell_ ~/ RutaPuzzle.size) * step + cell * .14,
            width: cell * .72,
            height: cell * .72,
            // Su casilla ya la dice.
            child: ExcludeSemantics(
              child: _Number(
                number: number,
                collected: order.containsKey(cell_),
                deny: _denied == cell_ && _deny.isAnimating
                    ? _deny.value
                    : null,
                invite: number == 1 && path.isEmpty ? _invite.value : null,
                ink: scheme.onSurface,
                gold: scheme.primary,
                paper: scheme.surface,
                onGold: scheme.onPrimary,
                negative: colors.negative,
              ),
            ),
          ),
        if (head != null)
          Positioned(
            left: head.dx - cell * .36,
            top: head.dy - cell * .36,
            width: cell * .72,
            height: cell * .72,
            child: ExcludeSemantics(
              child: _Head(
                size: cell * .72,
                ring: scheme.primary,
                fill: gameCardColor(context),
                ink: scheme.onSurface,
                number: _grow.value >= 1
                    ? _board.puzzle.numbers[path.last]
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  /// El salto de una casilla cuando el brillo pasa por ella.
  static double _popAt(double shine, double at) {
    final local = ((shine - at * .7) / .2).clamp(0.0, 1.0);
    return math.sin(local * math.pi);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.lit,
    required this.pop,
    required this.won,
    required this.radius,
    required this.shake,
    required this.negative,
  });
  final bool lit, won;
  final double pop, radius;

  /// El meneo de «ahí no» (0 → 1), si se acaba de tocar.
  final double? shake;
  final Color negative;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final no = shake;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.translationValues(
        no == null ? 0 : math.sin(no * math.pi * 5) * 4 * (1 - no),
        0,
        0,
      )..scaleByDouble(1 + .08 * pop, 1 + .08 * pop, 1, 1),
      child: AnimatedContainer(
        duration: motionDuration(context, PistoMotion.fast),
        decoration: BoxDecoration(
          color: no != null
              ? negative.withValues(alpha: .3)
              : lit
              ? scheme.primary.withValues(alpha: won ? .3 + .25 * pop : .2)
              : scheme.surfaceContainerHighest.withValues(alpha: .7),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

/// El trazo: grueso, redondeado y dorado; al ganar, una franja clara lo
/// recorre de principio a fin.
class _TrailPainter extends CustomPainter {
  _TrailPainter({
    required this.points,
    required this.color,
    required this.shine,
    required this.width,
  });
  final List<Offset> points;
  final Color color;
  final double? shine;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final t = shine;
    if (t == null) return;
    // El brillo: un tramo claro que avanza por el camino.
    final metric = path.computeMetrics().first;
    final at =
        metric.length * Curves.easeInOut.transform((t / .85).clamp(0.0, 1.0));
    final glow = metric.extractPath(math.max(0, at - metric.length * .18), at);
    canvas.drawPath(
      glow,
      Paint()
        ..color = Colors.white.withValues(alpha: .7 * (1 - t * .6))
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * .45
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TrailPainter old) => true;
}

/// Una moneda numerada: en tinta hasta que se recoge, entonces se vuelve
/// dorada con un salto. La 1 invita a empezar (dos ondas al aparecer).
class _Number extends StatelessWidget {
  const _Number({
    required this.number,
    required this.collected,
    required this.deny,
    required this.invite,
    required this.ink,
    required this.gold,
    required this.paper,
    required this.onGold,
    required this.negative,
  });
  final int number;
  final bool collected;
  final double? deny, invite;
  final Color ink, gold, paper, onGold, negative;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shake = deny == null
        ? 0.0
        : math.sin(deny! * math.pi * 5) * 4 * (1 - deny!);
    return Transform.translate(
      offset: Offset(shake, 0),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (invite != null)
            for (final delay in const [0.0, .45])
              Builder(
                builder: (context) {
                  final t = ((invite! - delay) / .55).clamp(0.0, 1.0);
                  if (t <= 0 || t >= 1) return const SizedBox.shrink();
                  return Transform.scale(
                    scale: 1 + .7 * t,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: gold.withValues(alpha: 1 - t),
                          width: 3,
                        ),
                      ),
                    ),
                  );
                },
              ),
          TweenAnimationBuilder<double>(
            key: ValueKey(collected),
            tween: Tween(begin: collected ? 0 : 1, end: 1),
            duration: motionDuration(context, PistoMotion.springDuration),
            curve: PistoMotion.spring,
            builder: (context, t, child) => Transform.scale(
              scale: collected ? 1 + .25 * (1 - t) : 1,
              child: child,
            ),
            child: AnimatedContainer(
              duration: motionDuration(context, PistoMotion.fast),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: deny != null
                    ? negative
                    : collected
                    ? gold
                    : ink,
                shape: BoxShape.circle,
                border: collected ? Border.all(color: ink, width: 2.5) : null,
              ),
              child: Text(
                '$number',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: collected ? onGold : paper,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La alcancía en la punta del trazo. Sobre una moneda recién recogida
/// muestra su número, para que se sepa cuál va.
class _Head extends StatelessWidget {
  const _Head({
    required this.size,
    required this.ring,
    required this.fill,
    required this.ink,
    required this.number,
  });
  final double size;
  final Color ring, fill, ink;
  final int? number;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: fill,
      shape: BoxShape.circle,
      border: Border.all(color: ring, width: 3),
      boxShadow: const [
        BoxShadow(
          color: Color(0x33000000),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    alignment: Alignment.center,
    child: AnimatedSwitcher(
      duration: motionDuration(context, PistoMotion.fast),
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: number == null
          ? Icon(
              LucideIcons.piggyBank,
              key: const ValueKey('piggy'),
              size: size * .6,
              color: ink,
            )
          : Text(
              '$number',
              key: ValueKey(number),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800, color: ink),
            ),
    ),
  );
}
