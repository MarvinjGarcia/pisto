import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/brand/junta_pisto.dart';
import '../../core/brand/pisto_loading.dart';
import '../../core/mascot/mascot.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import 'equilibrio/equilibrio_puzzle.dart';
import 'equilibrio/equilibrio_view.dart';
import 'game_widgets.dart';
import 'games_store.dart';
import 'ruta/ruta_puzzle.dart';
import 'ruta/ruta_view.dart';

/// Qué se juega en la espera del arranque.
enum _Pick { junta, ruta, equilibrio }

/// Los tres juegos en la espera larga del arranque: arriba se elige, abajo se
/// juega. Junta pisto es el de siempre; los otros dos son las partidas del
/// día, las mismas que en Más → Juegos, y quedan donde se dejaron.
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

  /// Con la del día ya resuelta, se juegan libres.
  static EquilibrioBoard? _freeEquilibrio;
  static RutaBoard? _freeRuta;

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
    _freeEquilibrio = null;
    _freeRuta = null;
  }

  @override
  State<WaitingGames> createState() => _WaitingGamesState();
}

class _WaitingGamesState extends State<WaitingGames> {
  final _equilibrioKey = GlobalKey<EquilibrioBoardViewState>();
  final _rutaKey = GlobalKey<RutaBoardViewState>();
  GameClock? _clock;
  PuzzleGame? _clockFor;
  PuzzleWin? _win;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  PuzzleGame? get _game => switch (WaitingGames._pick) {
    _Pick.junta => null,
    _Pick.ruta => PuzzleGame.ruta,
    _Pick.equilibrio => PuzzleGame.equilibrio,
  };

  @override
  void initState() {
    super.initState();
    GamesStore.instance.load();
  }

  @override
  void dispose() {
    _keepClock();
    super.dispose();
  }

  void _keepClock() {
    final game = _clockFor, clock = _clock;
    if (game != null && clock != null && _win == null && _isDaily(game)) {
      clock.stop();
      PuzzleSessions.keepElapsed(game, clock.elapsed);
    }
  }

  void _choose(_Pick pick) {
    if (pick == WaitingGames._pick) return;
    Haptics.selection();
    _keepClock();
    setState(() {
      WaitingGames._pick = pick;
      _win = null;
      _clock = null;
      _clockFor = null;
    });
  }

  GameClock _clockOf(PuzzleGame game, bool moved) {
    if (_clockFor != game || _clock == null) {
      _clockFor = game;
      _clock = GameClock(
        _isDaily(game) ? PuzzleSessions.elapsed(game) : Duration.zero,
      );
      if (moved) _clock!.start();
    }
    return _clock!;
  }

  bool _isDaily(PuzzleGame game) =>
      GamesStore.instance.solvedToday(game, _now) == null;

  void _changed(PuzzleGame game, bool moved) {
    if (moved) {
      if (_isDaily(game)) WaitingGames._touched = game;
      final clock = _clockOf(game, moved);
      if (!clock.running) clock.start();
    }
    setState(() {});
  }

  Future<void> _solved(PuzzleGame game, int hints) async {
    final clock = _clockOf(game, true)..stop();
    final daily = _isDaily(game);
    if (daily) {
      PuzzleSessions.finish(game);
    } else {
      WaitingGames._freeEquilibrio = null;
      WaitingGames._freeRuta = null;
    }
    if (WaitingGames._touched == game) WaitingGames._touched = null;
    final now = _now;
    final win = await GamesStore.instance.recordWin(
      game,
      daily: daily,
      seconds: clock.seconds < 1 ? 1 : clock.seconds,
      hints: hints,
      now: now,
    );
    if (mounted) setState(() => _win = win);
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
              key: ValueKey('${WaitingGames._pick}-${_win != null}'),
              child: _body(context),
            ),
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final game = _game;
    if (game == null) return JuntaPistoGame(closing: widget.closing);
    if (_win case final win?) {
      return _MiniResult(
        win: win,
        onAgain: () => setState(() {
          _win = null;
          _clock = null;
          _clockFor = null;
        }),
      );
    }
    final now = _now;
    final daily = _isDaily(game);
    final (Widget board, bool moved, bool canUndo) = switch (game) {
      PuzzleGame.equilibrio => () {
        final b = daily
            ? PuzzleSessions.equilibrio(now)
            : WaitingGames._freeEquilibrio ??= EquilibrioBoard(
                EquilibrioPuzzle.generate(math.Random()),
              );
        return (
          EquilibrioBoardView(
            key: _equilibrioKey,
            board: b,
            compact: true,
            onChanged: () => _changed(game, b.moved),
            onSolved: () => _solved(game, b.hints),
          ),
          b.moved,
          b.canUndo,
        );
      }(),
      PuzzleGame.ruta => () {
        final b = daily
            ? PuzzleSessions.ruta(now)
            : WaitingGames._freeRuta ??= RutaBoard(
                RutaPuzzle.generate(math.Random()),
              );
        return (
          RutaBoardView(
            key: _rutaKey,
            board: b,
            compact: true,
            onChanged: () => _changed(game, b.moved),
            onSolved: () => _solved(game, b.hints),
          ),
          b.moved,
          b.path.isNotEmpty,
        );
      }(),
    };
    final clock = _clockOf(game, moved);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              board,
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: GameToolButton(
                      icon: LucideIcons.undo2,
                      label: 'Deshacer',
                      onPressed: canUndo
                          ? () {
                              _equilibrioKey.currentState?.undo();
                              _rutaKey.currentState?.undo();
                            }
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GameToolButton(
                      icon: LucideIcons.lightbulb,
                      label: 'Pista',
                      onPressed: () {
                        _equilibrioKey.currentState?.hint();
                        _rutaKey.currentState?.hint();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  GameClockPill(clock: clock),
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
                    'En ${formatClock(win.seconds)}'
                    '${win.streak > 0 ? ' · racha de ${win.streak} ${win.streak == 1 ? 'día' : 'días'}' : ''}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  WeekDots(week: win.week, size: 30),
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
