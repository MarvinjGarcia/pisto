import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/row_card.dart';
import 'equilibrio/equilibrio_puzzle.dart';
import 'game_clock.dart';
import 'game_widgets.dart';
import 'puzzle.dart';
import 'puzzle_sessions.dart';
import 'ruta/ruta_puzzle.dart';

/// La partida de hoy de un juego: su tablero de verdad en pequeño, como está
/// ahora, y si falta, va a medias o ya se resolvió. Con letra grande el tablero
/// va a un lado.
class DailyTile extends StatelessWidget {
  const DailyTile({
    super.key,
    required this.session,
    required this.seconds,
    required this.hints,
    required this.onTap,
  });
  final PuzzleSession session;

  /// Lo que tomó resolverla, o `null` si falta; [hints], si se sabe.
  final int? seconds, hints;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final income = PistoColors.of(context).income;
    final game = session.game;
    final seconds = this.seconds, hints = this.hints;
    final solved = seconds != null;
    final paused = !solved && session.unfinished;
    final percent = (session.board.progress * 100).round();
    final status = solved
        ? 'En ${formatClock(seconds)}'
        : paused
        ? 'A medias, ${formatClock(session.clock.seconds)}'
        : 'Sin empezar';
    final spoken = solved
        ? 'resuelta en ${formatClock(seconds)}'
              '${hints == null ? '' : ', ${describeHints(hints)}'}'
        : paused
        ? 'a medias, al $percent por ciento'
        : 'sin empezar';
    final small = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    final board = AspectRatio(
      aspectRatio: 1,
      child: PuzzleMini(board: session.board, solved: solved),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          game.short,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 1),
        if (solved)
          Row(
            children: [
              Icon(LucideIcons.circleCheck, size: 15, color: income),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  status,
                  style: small?.copyWith(
                    color: income,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          )
        else
          Text(status, style: small),
        if (solved && hints != null)
          Text(switch (hints) {
            0 => 'Sin pistas',
            1 => '1 pista',
            _ => '$hints pistas',
          }, style: small),
        if (paused) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: session.board.progress,
              minHeight: 6,
              color: scheme.primary,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ],
    );
    return Semantics(
      button: true,
      label: '${game.title}, la partida de hoy: $spoken',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        grows: true,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: gameCardColor(context),
            borderRadius: BorderRadius.circular(24),
          ),
          child: largeText(context)
              ? Row(
                  children: [
                    SizedBox(width: 96, child: board),
                    const SizedBox(width: 14),
                    Expanded(child: words),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [board, const SizedBox(height: 10), words],
                ),
        ),
      ),
    );
  }
}

/// Un tablero en pequeño, solo para verse. Con [solved] y sin las jugadas (se
/// resolvió antes de que se guardaran) enseña la solución.
class PuzzleMini extends StatelessWidget {
  const PuzzleMini({super.key, required this.board, this.solved = false});
  final PuzzleBoard board;
  final bool solved;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PistoColors.of(context);
    final tile = scheme.surfaceContainerHighest.withValues(alpha: .7);
    return RepaintBoundary(
      child: CustomPaint(
        painter: switch (board) {
          final EquilibrioBoard board => _EquilibrioMini(
            marks: [
              for (final (i, mark) in board.marks.indexed)
                solved ? board.puzzle.answer(i) : mark,
            ],
            tile: tile,
            income: colors.income,
            expense: colors.negative,
          ),
          final RutaBoard board => _RutaMini(
            path: solved && !board.solved
                ? board.puzzle.solution
                : [...board.path],
            coins: board.puzzle.numbers,
            tile: tile,
            gold: scheme.primary,
            onGold: scheme.onPrimary,
            ink: scheme.onSurface,
            paper: scheme.surface,
            font: Theme.of(context).textTheme.titleSmall?.fontFamily,
          ),
          _ => null,
        },
      ),
    );
  }
}

/// Las 36 casillas, como en el tablero grande.
abstract class _Mini extends CustomPainter {
  const _Mini(this.tile);
  final Color tile;

  static const _size = 6;

  double _cell(Size size) => size.width / (_size + (_size - 1) * .1);

  Offset _center(int i, double cell) => Offset(
    (i % _size) * cell * 1.1 + cell / 2,
    (i ~/ _size) * cell * 1.1 + cell / 2,
  );

  void _tiles(Canvas canvas, double cell, Color Function(int) color) {
    for (var i = 0; i < _size * _size; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: _center(i, cell), width: cell, height: cell),
          Radius.circular(cell * .26),
        ),
        Paint()..color = color(i),
      );
    }
  }
}

class _EquilibrioMini extends _Mini {
  const _EquilibrioMini({
    required this.marks,
    required Color tile,
    required this.income,
    required this.expense,
  }) : super(tile);
  final List<EquilibrioMark> marks;
  final Color income, expense;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = _cell(size);
    _tiles(canvas, cell, (_) => tile);
    for (final (i, mark) in marks.indexed) {
      if (mark == EquilibrioMark.empty) continue;
      canvas.drawCircle(
        _center(i, cell),
        cell * .4,
        Paint()..color = mark == EquilibrioMark.income ? income : expense,
      );
    }
  }

  @override
  bool shouldRepaint(_EquilibrioMini old) => true;
}

class _RutaMini extends _Mini {
  const _RutaMini({
    required this.path,
    required this.coins,
    required Color tile,
    required this.gold,
    required this.onGold,
    required this.ink,
    required this.paper,
    required this.font,
  }) : super(tile);
  final List<int> path;
  final Map<int, int> coins;
  final Color gold, onGold, ink, paper;
  final String? font;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = _cell(size);
    final lit = path.toSet();
    _tiles(
      canvas,
      cell,
      (i) => lit.contains(i) ? gold.withValues(alpha: .2) : tile,
    );
    if (path.length > 1) {
      final trail = Path();
      for (final (k, i) in path.indexed) {
        final at = _center(i, cell);
        k == 0 ? trail.moveTo(at.dx, at.dy) : trail.lineTo(at.dx, at.dy);
      }
      canvas.drawPath(
        trail,
        Paint()
          ..color = gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * .34
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (final MapEntry(key: i, value: number) in coins.entries) {
      final at = _center(i, cell), got = lit.contains(i);
      canvas.drawCircle(at, cell * .4, Paint()..color = got ? gold : ink);
      if (got) {
        canvas.drawCircle(
          at,
          cell * .4,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * .07,
        );
      }
      final text = TextPainter(
        text: TextSpan(
          text: '$number',
          style: TextStyle(
            fontFamily: font,
            color: got ? onGold : paper,
            fontSize: cell * .5,
            height: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_RutaMini old) => true;
}
