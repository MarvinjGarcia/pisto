import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/motion/motion.dart';
import '../../core/widgets/screen_title.dart';
import 'game_widgets.dart';
import 'games_store.dart';
import 'puzzle_play.dart';
import 'puzzle_result.dart';
import 'puzzle_rules.dart';
import 'puzzle_sessions.dart';

/// Un rompecabezas en su pantalla: el tablero, el reloj, deshacer y pista,
/// cómo se juega y, al resolverlo, el resultado y qué jugar después.
///
/// La partida del día es la misma para todos ese día y se retoma donde
/// quedó; si ya se resolvió, se ofrecen la otra de hoy y las libres. Con
/// [warmup] (abierta mientras el servidor despierta) dice arriba cómo va.
class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({
    super.key,
    required this.game,
    this.warmup,
    this.now,
    this.random,
  });

  final PuzzleGame game;
  final ServerWarmup? warmup;

  /// Para pruebas: la fecha y el azar de las partidas libres.
  final DateTime Function()? now;
  final math.Random? random;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen>
    with PuzzlePlay<PuzzleScreen> {
  late PuzzleGame _game = widget.game;
  int _round = 0;

  /// Las reglas, abiertas para quien aún no ha jugado.
  bool _explain = false;

  @override
  DateTime get now => widget.now?.call() ?? DateTime.now();
  GamesStore get _store => GamesStore.instance;

  @override
  void initState() {
    super.initState();
    _openDaily(_game);
    // Lo guardado casi siempre ya se leyó al abrir la app; si no, se pone en
    // cuanto llega, salvo que ya se esté jugando.
    Future.wait([_store.load(), sessions.load()]).then((_) {
      if (!mounted || (session?.board.moved ?? false)) return;
      final solved = _store.solvedToday(_game, now) != null;
      final same = solved
          ? session == null
          : identical(session, sessions.daily(_game, now));
      if (!same) setState(() => _openDaily(_game));
    });
  }

  /// La de hoy de [game]; sin partida en pantalla si ya está resuelta.
  void _openDaily(PuzzleGame game) {
    _game = game;
    _show(
      _store.solvedToday(game, now) == null ? sessions.daily(game, now) : null,
    );
  }

  void _show(PuzzleSession? session) {
    _round++;
    _explain = !_store.knows(_game);
    take(session);
  }

  void _free(PuzzleLevel level) {
    _store.useLevel(level);
    setState(
      () =>
          _show(sessions.startFree(_game, level: level, random: widget.random)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = this.session, win = this.win;
    final playing = session != null && win == null;
    final next = PuzzleNext(
      game: _game,
      now: now,
      onOther: () => setState(() => _openDaily(_game.other)),
      onResume: () => setState(() => _show(sessions.free(_game))),
      onFree: _free,
      onExit: () => Navigator.of(context).maybePop(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: ScreenTitle(
            _game.title,
            subtitle: session == null
                ? 'Partida del día'
                : describeSession(session, now: now),
            trailing: playing ? GameClockPill(clock: session.clock) : null,
          ),
        ),
        if (widget.warmup case final warmup?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: ServerStatusBanner(warmup: warmup),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: motionDuration(context, PistoMotion.slow),
            switchInCurve: PistoMotion.curve,
            switchOutCurve: PistoMotion.curve,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: .96, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey((_round, playing)),
              child: win != null
                  ? PuzzleResultView(win: win, next: next)
                  : session == null
                  ? PuzzleSolvedView(game: _game, now: now, next: next)
                  : _play(session),
            ),
          ),
        ),
      ],
    );
  }

  Widget _play(PuzzleSession session) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            buildBoard(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: GameToolButton(
                    icon: LucideIcons.undo2,
                    label: 'Deshacer',
                    onPressed: session.board.canUndo ? undo : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GameToolButton(
                    icon: LucideIcons.lightbulb,
                    label: 'Pista',
                    onPressed: hint,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            PuzzleRules(
              key: ValueKey((_game, _explain)),
              game: _game,
              open: _explain,
            ),
          ],
        ),
      ),
    ),
  );
}
