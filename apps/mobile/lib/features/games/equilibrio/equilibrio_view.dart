import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/motion/haptics.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/semantic_colors.dart';
import '../game_widgets.dart';
import '../puzzle_board_view.dart';
import 'equilibrio_puzzle.dart';

/// El tablero de Equilibrio, con todo su movimiento: la moneda gira al
/// cambiar, las casillas con un error se marcan y tiemblan una vez, la pista
/// se ilumina con las monedas en que se apoya, cada fila y columna dice cuántos
/// lleva (y se pone en verde al cuadrar) y, al resolverlo, las monedas saltan en
/// ola de una esquina a la otra. Debajo, el error explicado, la pista o cómo se
/// juega.
class EquilibrioBoardView extends PuzzleBoardView {
  const EquilibrioBoardView({
    super.key,
    required this.board,
    required super.onChanged,
    required super.onWon,
    required super.onCelebrated,
    super.compact,
  });

  final EquilibrioBoard board;

  @override
  State<EquilibrioBoardView> createState() => EquilibrioBoardViewState();
}

class EquilibrioBoardViewState extends PuzzleBoardViewState<EquilibrioBoardView>
    with TickerProviderStateMixin {
  /// Para llegar a «gasto» se pasa por «ingreso»: un error nuevo se dice cuando
  /// la persona deja de tocar, no a medio camino.
  static const _patience = Duration(milliseconds: 650);

  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// La casilla dada que se tocó (se niega con un meneo).
  int? _refused;

  /// La última pista, hasta la siguiente jugada.
  EquilibrioHint? _hint;

  /// Lo que está mal y ya se dijo.
  EquilibrioIssue? _issue;
  Set<int> _errors = {};
  Timer? _scolding;
  bool _won = false;

  EquilibrioBoard get _board => widget.board;

  @override
  void initState() {
    super.initState();
    _review();
    _wave.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onCelebrated();
    });
  }

  @override
  void didUpdateWidget(covariant EquilibrioBoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Otro tablero (una partida nueva): de cero, sin la ola de la anterior.
    if (oldWidget.board != widget.board) {
      _scolding?.cancel();
      _wave.reset();
      _won = false;
      _hint = null;
      _refused = null;
      _review();
    }
  }

  /// Marca todo lo que hoy está mal.
  void _review() {
    final issues = _board.issues();
    _errors = issues.cells;
    _issue = issues.first;
  }

  @override
  void dispose() {
    _scolding?.cancel();
    _shake.dispose();
    _glow.dispose();
    _wave.dispose();
    super.dispose();
  }

  void _tap(int cell) {
    if (_won) return;
    if (!_board.cycle(cell)) {
      Haptics.snap();
      setState(() => _refused = cell);
      _play(_shake);
      return;
    }
    Haptics.selection();
    _after(patient: true);
  }

  @override
  void undo() {
    if (_won || _board.undo() == null) return;
    _after();
  }

  @override
  void hint() {
    if (_won) return;
    final hint = _board.hint();
    if (hint == null) return;
    Haptics.snap();
    _after(hint: hint);
    _play(_glow);
  }

  void _play(AnimationController controller) {
    if (reduceMotion(context)) {
      controller.value = 1;
    } else {
      controller.forward(from: 0);
    }
  }

  /// Después de una jugada. Lo que se arregló se desmarca en el acto; lo nuevo
  /// que esté mal, si fue un toque ([patient]), espera a que se deje de tocar.
  void _after({EquilibrioHint? hint, bool patient = false}) {
    _scolding?.cancel();
    final now = _board.issues();
    final fresh = now.cells.difference(_errors).isNotEmpty;
    setState(() {
      _hint = hint;
      _refused = null;
      if (fresh && patient) {
        _errors = _errors.intersection(now.cells);
        if (!(_issue?.cells.every(_errors.contains) ?? true)) _issue = null;
      } else {
        _review();
      }
    });
    if (fresh) patient ? _scolding = Timer(_patience, _scold) : _scold();
    widget.onChanged();
    if (_board.solved) {
      setState(() => _won = true);
      Haptics.saved();
      widget.onWon();
      _wave.duration = motionDuration(
        context,
        const Duration(milliseconds: 1500),
      );
      if (_wave.duration == Duration.zero) {
        widget.onCelebrated();
      } else {
        _wave.forward(from: 0);
      }
    }
  }

  void _scold() {
    if (!mounted) return;
    setState(_review);
    if (_errors.isEmpty) return;
    Haptics.snap();
    _play(_shake);
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GameCard(
          padding: EdgeInsets.all(compact ? 10 : 14),
          child: LayoutBuilder(
            builder: (context, box) {
              const size = EquilibrioBoard.size;
              final gap = compact ? 4.0 : 5.0;
              final counter = compact ? 30.0 : 36.0;
              final cell = math.min(
                (box.maxWidth - counter - gap * size) / size,
                compact ? 44.0 : 52.0,
              );
              final grid = cell * size + gap * (size - 1);
              return Center(
                child: SizedBox(
                  width: grid + gap + counter,
                  height: grid + gap + counter * .8,
                  child: Stack(
                    children: [
                      for (var i = 0; i < size * size; i++)
                        Positioned(
                          left: (i % size) * (cell + gap),
                          top: (i ~/ size) * (cell + gap),
                          width: cell,
                          height: cell,
                          child: _cell(i, cell),
                        ),
                      for (var line = 0; line < size; line++) ...[
                        Positioned(
                          left: grid + gap,
                          top: line * (cell + gap),
                          width: counter,
                          height: cell,
                          child: _LineCount(
                            board: _board,
                            index: line,
                            column: false,
                          ),
                        ),
                        Positioned(
                          left: line * (cell + gap),
                          top: grid + gap,
                          width: cell,
                          height: counter * .8,
                          child: _LineCount(
                            board: _board,
                            index: line,
                            column: true,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        SizedBox(height: compact ? 6 : 10),
        // La pista recién pedida va primero: lo que siga mal sigue marcado.
        switch ((_hint, _issue)) {
          (final hint?, _) => GameMessage(
            hint.message,
            tone: GameTone.hint,
            compact: compact,
          ),
          (_, final issue?) => GameMessage(
            issue.message,
            tone: GameTone.error,
            compact: compact,
          ),
          _ => GameMessage(
            _won
                ? '¡Todo cuadra!'
                : 'Toca una casilla: vacía → ingreso → gasto.',
            compact: compact,
          ),
        },
      ],
    );
  }

  Widget _cell(int i, double size) {
    final mark = _board.marks[i];
    final given = _board.isGiven(i);
    final error = _errors.contains(i);
    final row = i ~/ EquilibrioBoard.size, col = i % EquilibrioBoard.size;
    final label = switch (mark) {
      EquilibrioMark.empty => 'vacía',
      EquilibrioMark.income => 'ingreso',
      EquilibrioMark.expense => 'gasto',
    };
    return Semantics(
      button: !given,
      label:
          'Fila ${row + 1}, columna ${col + 1}: $label'
          '${given ? ', dada' : ''}${error ? ', con error' : ''}',
      excludeSemantics: true,
      onTap: () => _tap(i),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tap(i),
        child: AnimatedBuilder(
          animation: Listenable.merge([_shake, _glow, _wave]),
          builder: (context, child) {
            var dx = 0.0, dy = 0.0, scale = 1.0;
            if ((error || _refused == i) && _shake.isAnimating) {
              final t = _shake.value;
              dx = math.sin(t * math.pi * 5) * 4 * (1 - t);
            }
            if (_won) {
              // La ola: de la esquina de arriba a la de abajo.
              final start = (row + col) * .055;
              final local = ((_wave.value - start) / .38).clamp(0.0, 1.0);
              final hop = math.sin(local * math.pi);
              dy = -9 * hop;
              scale = 1 + .1 * hop;
            }
            return Transform.translate(
              offset: Offset(dx, dy),
              child: Transform.scale(scale: scale, child: child),
            );
          },
          child: _CellFace(
            mark: mark,
            given: given,
            error: error,
            glow: _hint?.cell == i ? _glow : null,
            reason: _hint?.because.contains(i) ?? false,
            won: _won,
            size: size,
          ),
        ),
      ),
    );
  }
}

/// El fondo de la casilla y su moneda. La moneda entra y sale girando, como
/// si se volteara.
class _CellFace extends StatelessWidget {
  const _CellFace({
    required this.mark,
    required this.given,
    required this.error,
    required this.glow,
    required this.reason,
    required this.won,
    required this.size,
  });
  final EquilibrioMark mark;
  final bool given, error, won;

  /// La casilla de la pista.
  final Animation<double>? glow;

  /// La pista se apoya en esta casilla.
  final bool reason;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final radius = BorderRadius.circular(size * .26);
    final fast = motionDuration(context, PistoMotion.fast);
    final coin = size * .84;
    return AnimatedContainer(
      duration: fast,
      decoration: BoxDecoration(
        color: won
            ? colors.income.withValues(alpha: .12)
            : error
            ? colors.negative.withValues(alpha: .14)
            : reason || glow != null
            ? scheme.primary.withValues(alpha: .3)
            : scheme.surfaceContainerHighest.withValues(alpha: .7),
        borderRadius: radius,
        border: Border.all(
          color: error
              ? colors.negative
              : glow != null && !won
              ? scheme.primary
              : Colors.transparent,
          width: 2.5,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (glow != null)
            AnimatedBuilder(
              animation: glow!,
              builder: (context, _) {
                final t = glow!.value;
                if (t >= 1) return const SizedBox.shrink();
                return Container(
                  width: size * (.7 + .5 * t),
                  height: size * (.7 + .5 * t),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 1 - t),
                      width: 4,
                    ),
                  ),
                );
              },
            ),
          AnimatedSwitcher(
            duration: motionDuration(
              context,
              const Duration(milliseconds: 280),
            ),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, child) {
                final v = animation.value;
                return Opacity(
                  opacity: v.clamp(0.0, 1.0),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .002)
                      ..rotateY((1 - v) * math.pi / 2)
                      ..scaleByDouble(
                        .8 + .2 * Curves.easeOutBack.transform(v),
                        .8 + .2 * Curves.easeOutBack.transform(v),
                        1,
                        1,
                      ),
                    child: child,
                  ),
                );
              },
            ),
            child: mark == EquilibrioMark.empty
                ? SizedBox.square(key: const ValueKey('empty'), dimension: coin)
                : _Coin(
                    key: ValueKey(mark),
                    income: mark == EquilibrioMark.income,
                    given: given,
                    size: coin,
                  ),
          ),
        ],
      ),
    );
  }
}

class _Coin extends StatelessWidget {
  const _Coin({
    super.key,
    required this.income,
    required this.given,
    required this.size,
  });
  final bool income, given;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final fill = income ? colors.income : colors.negative;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        // La dada lleva un filo de tinta: esa no se cambia.
        border: given
            ? Border.all(color: scheme.onSurface, width: 2.2)
            : Border.all(color: Colors.white.withValues(alpha: .35), width: 3),
        boxShadow: [
          BoxShadow(
            color: fill.withValues(alpha: .28),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        income ? LucideIcons.plus : LucideIcons.minus,
        size: size * .5,
        color: inkOn(context, fill),
      ),
    );
  }
}

/// Cuántos ingresos y gastos lleva una fila o columna: tres puntos verdes y
/// tres rojos que se llenan; si sobra alguno, el grupo se marca. Al cuadrar
/// (3 y 3) se vuelve una palomita verde.
class _LineCount extends StatelessWidget {
  const _LineCount({
    required this.board,
    required this.index,
    required this.column,
  });
  final EquilibrioBoard board;
  final int index;
  final bool column;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final (income, expense) = board.count(index, column: column);
    final done = income == 3 && expense == 3;
    Widget pips(int count, Color color) {
      final over = count > 3;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var k = 0; k < 3; k++)
            AnimatedContainer(
              duration: motionDuration(context, PistoMotion.fast),
              curve: Curves.easeOut,
              width: 6,
              height: 6,
              margin: EdgeInsets.only(left: k == 0 ? 0 : 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: k < count
                    ? color
                    : scheme.outlineVariant.withValues(alpha: .7),
                border: over
                    ? Border.all(color: scheme.onSurface, width: 1.5)
                    : null,
              ),
            ),
        ],
      );
    }

    return ExcludeSemantics(
      child: Center(
        child: AnimatedSwitcher(
          duration: motionDuration(context, PistoMotion.standard),
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: CurvedAnimation(
              parent: animation,
              curve: PistoMotion.spring,
            ),
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: done
              ? Container(
                  key: const ValueKey('done'),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colors.income.withValues(alpha: .16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.check,
                    size: 15,
                    color: colors.income,
                  ),
                )
              : Column(
                  key: const ValueKey('pips'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    pips(income, colors.income),
                    const SizedBox(height: 4),
                    pips(expense, colors.negative),
                  ],
                ),
        ),
      ),
    );
  }
}
