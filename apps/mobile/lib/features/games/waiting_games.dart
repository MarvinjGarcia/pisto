import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/brand/junta_pisto.dart';
import '../../core/brand/pisto_loading.dart';
import '../../core/mascot/mascot.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import 'game_clock.dart';
import 'game_widgets.dart';
import 'games_store.dart';
import 'puzzle.dart';
import 'puzzle_play.dart';
import 'puzzle_sessions.dart';

/// Qué se juega en la espera del arranque.
enum _Pick { junta, ruta, equilibrio }

/// Los tres juegos en la espera larga del arranque: arriba se elige, abajo se
/// juega. Junta pisto es el de siempre; los otros dos son las partidas del
/// día, las mismas que en Más → Juegos, y quedan donde se dejaron. Con la del
/// día ya resuelta, se juega la libre.
class WaitingGames extends StatefulWidget {
  const WaitingGames({super.key, required this.closing, this.now});

  final bool closing;
  final DateTime Function()? now;

  /// Para la pantalla de carga.
  static WaitingGame get game => WaitingGame(
    build: (context, closing) => WaitingGames(closing: closing),
    started: () => _touched != null,
  );

  static _Pick _pick = _Pick.junta;

  /// El rompecabezas del día que se empezó en la espera sin terminar.
  static PuzzleGame? _touched;

  /// Al entrar a la app: si quedó una partida a medias en la espera, cuál
  /// (una sola vez).
  static PuzzleGame? takeUnfinished() {
    final game = _touched;
    _touched = null;
    return game;
  }

  @visibleForTesting
  static void reset() {
    _pick = _Pick.junta;
    _touched = null;
  }

  @override
  State<WaitingGames> createState() => _WaitingGamesState();
}

class _WaitingGamesState extends State<WaitingGames>
    with PuzzlePlay<WaitingGames> {
  @override
  DateTime get now => widget.now?.call() ?? DateTime.now();

  static PuzzleGame? get _game => switch (WaitingGames._pick) {
    _Pick.junta => null,
    _Pick.ruta => PuzzleGame.ruta,
    _Pick.equilibrio => PuzzleGame.equilibrio,
  };

  @override
  void initState() {
    super.initState();
    take(_next());
    Future.wait([GamesStore.instance.load(), sessions.load()]).then((_) {
      if (!mounted || (session?.board.moved ?? false)) return;
      final next = _next();
      if (!identical(next, session)) setState(() => take(next));
    });
  }

  /// La partida del juego elegido: la de hoy o, si ya está resuelta, una libre.
  PuzzleSession? _next() {
    final game = _game;
    if (game == null) return null;
    if (GamesStore.instance.solvedToday(game, now) == null) {
      return sessions.daily(game, now);
    }
    return sessions.free(game) ?? sessions.startFree(game);
  }

  void _choose(_Pick pick) {
    if (pick == WaitingGames._pick) return;
    Haptics.selection();
    setState(() {
      WaitingGames._pick = pick;
      take(_next());
    });
  }

  @override
  void changed() {
    final session = this.session!;
    if (session.daily && session.unfinished) {
      WaitingGames._touched = session.game;
    }
    super.changed();
  }

  @override
  void won() {
    if (WaitingGames._touched == session!.game) WaitingGames._touched = null;
    super.won();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Semantics(
            label: 'Elige a qué jugar',
            container: true,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  for (final (pick, label) in const [
                    (_Pick.junta, 'Junta pisto'),
                    (_Pick.ruta, 'La ruta'),
                    (_Pick.equilibrio, 'Equilibrio'),
                  ])
                    Expanded(
                      child: _Segment(
                        label: label,
                        selected: WaitingGames._pick == pick,
                        onTap: () => _choose(pick),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: AnimatedSwitcher(
            duration: motionDuration(context, PistoMotion.standard),
            switchInCurve: PistoMotion.curve,
            switchOutCurve: PistoMotion.curve,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, .03),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey((WaitingGames._pick, win != null)),
              child: _body(context),
            ),
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final session = this.session;
    if (session == null) return JuntaPistoGame(closing: widget.closing);
    if (win case final win?) {
      return _MiniResult(
        win: win,
        onAgain: () => setState(() => take(_next())),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              buildBoard(compact: true),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: GameToolButton(
                      icon: LucideIcons.undo2,
                      label: 'Deshacer',
                      onPressed: session.board.canUndo ? undo : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GameToolButton(
                      icon: LucideIcons.lightbulb,
                      label: 'Pista',
                      onPressed: hint,
                    ),
                  ),
                  const SizedBox(width: 8),
                  GameClockPill(clock: session.clock),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Una opción del selector: la elegida es una píldora blanca que se desliza.
class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: motionDuration(context, PistoMotion.standard),
          curve: PistoMotion.curve,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? gameCardColor(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x1A000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Resuelta en la espera: la mascota celebra, el tiempo y la racha.
class _MiniResult extends StatelessWidget {
  const _MiniResult({required this.win, required this.onAgain});
  final PuzzleWin win;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GameCard(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  const PistoMascot(pose: MascotPose.celebrate, size: 120),
                  Text(
                    win.game.cheer,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'En ${formatClock(win.seconds)}, ${describeHints(win.hints)}'
                    '${win.streak > 0 ? ' · racha de ${win.streak} ${win.streak == 1 ? 'día' : 'días'}' : ''}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  WeekDots(week: win.week, today: win.today, size: 30),
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: onAgain,
                    child: const Text('Jugar una libre'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
