import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/motion/haptics.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/semantic_colors.dart';
import '../game_widgets.dart';
import 'equilibrio_puzzle.dart';

/// El tablero de Equilibrio, con todo su movimiento: la moneda gira al
/// cambiar, las casillas con un error se marcan y tiemblan una vez, la pista
/// se ilumina, cada fila y columna dice cuántos lleva (y se pone en verde al
/// cuadrar) y, al resolverlo, las monedas saltan en ola de una esquina a la
/// otra. Debajo, el error explicado o cómo se juega.
///
/// Sirve en su pantalla y en la espera del arranque ([compact]).
class EquilibrioBoardView extends StatefulWidget {
  const EquilibrioBoardView({
    super.key,
    required this.board,
    required this.onChanged,
    required this.onSolved,
    this.compact = false,
  });

  final EquilibrioBoard board;

  /// Después de cada jugada (para el reloj y los botones de afuera).
  final VoidCallback onChanged;

  /// Cuando queda resuelto y terminó la ola.
  final VoidCallback onSolved;
  final bool compact;

  @override
  State<EquilibrioBoardView> createState() => EquilibrioBoardViewState();
}

class EquilibrioBoardViewState extends State<EquilibrioBoardView>
    with TickerProviderStateMixin {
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

  /// La casilla que llenó la pista.
  int? _hinted;
  Set<int> _errors = {};
  bool _won = false;

  EquilibrioBoard get _board => widget.board;

  @override
  void initState() {
    super.initState();
    _errors = _board.issues().cells;
    _wave.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onSolved();
    });
  }

  @override
  void didUpdateWidget(covariant EquilibrioBoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Otro tablero (una partida nueva): de cero, sin la ola de la anterior.
    if (oldWidget.board != widget.board) {
      _wave.reset();
      _won = false;
      _hinted = null;
      _refused = null;
      _errors = _board.issues().cells;
    }
  }

  @override
  void dispose() {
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
    _after(null);
  }

  /// Deshace la última jugada.
  void undo() {
    if (_won || _board.undo() == null) return;
    _after(null);
  }

  /// Pide una pista: la casilla se ilumina.
  void hint() {
    if (_won) return;
    final cell = _board.hint();
    if (cell == null) return;
    Haptics.snap();
    _after(cell);
    _play(_glow);
  }

  void _play(AnimationController controller) {
    if (reduceMotion(context)) {
      controller.value = 1;
    } else {
      controller.forward(from: 0);
    }
  }

  void _after(int? hinted) {
    final errors = _board.issues().cells;
    final fresh = errors.difference(_errors).isNotEmpty;
    setState(() {
      _hinted = hinted;
      _refused = null;
      _errors = errors;
    });
    if (fresh) {
      Haptics.snap();
      _play(_shake);
    }
    widget.onChanged();
    if (_board.solved) {
      setState(() => _won = true);
      Haptics.saved();
      _wave.duration = motionDuration(
        context,
        const Duration(milliseconds: 1500),
      );
      if (_wave.duration == Duration.zero) {
        widget.onSolved();
      } else {
        _wave.forward(from: 0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final issue = _board.issues().first;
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
        SizedBox(height: compact ? 8 : 12),
        // El error explicado, o cómo se juega: el mismo alto, sin saltos.
        SizedBox(
          height: 22,
          child: AnimatedSwitcher(
            duration: motionDuration(context, PistoMotion.fast),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, .4),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: Semantics(
              key: ValueKey(issue?.message ?? 'help'),
              liveRegion: issue != null,
              child: Row(
                mainAxisAlignment: issue == null
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  if (issue != null) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: PistoColors.of(context).negative,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      issue?.message ??
                          (_won
                              ? '¡Todo cuadra!'
                              : 'Toca una casilla: vacía → ingreso → gasto.'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: issue != null
                            ? PistoColors.of(context).negative
                            : scheme.onSurfaceVariant,
                        fontWeight: issue != null
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
            glow: _hinted == i ? _glow : null,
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
    required this.won,
    required this.size,
  });
  final EquilibrioMark mark;
  final bool given, error, won;
  final Animation<double>? glow;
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
            : scheme.surfaceContainerHighest.withValues(alpha: .7),
        borderRadius: radius,
        border: Border.all(
          color: error ? colors.negative : Colors.transparent,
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
        color: Colors.white,
        weight: 800,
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
