import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/format.dart';
import '../../core/mascot/mascot.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/screen_title.dart';
import 'equilibrio/equilibrio_puzzle.dart';
import 'equilibrio/equilibrio_view.dart';
import 'game_widgets.dart';
import 'games_store.dart';
import 'ruta/ruta_puzzle.dart';
import 'ruta/ruta_view.dart';

/// Un rompecabezas en su pantalla: el tablero, el reloj, deshacer y pista,
/// cómo se juega y, al resolverlo, el resultado.
///
/// La partida del día es la misma para todos ese día y se retoma donde
/// quedó; si ya se resolvió, se ofrece una libre. Con [warmup] (abierta
/// mientras el servidor despierta) dice arriba cómo va.
class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({
    super.key,
    required this.game,
    this.daily = true,
    this.warmup,
    this.now,
    this.random,
  });

  final PuzzleGame game;
  final bool daily;
  final ServerWarmup? warmup;

  /// Para pruebas: la fecha y el azar de las partidas libres.
  final DateTime Function()? now;
  final math.Random? random;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  late bool _daily = widget.daily;
  late Object _board;
  late GameClock _clock;
  final _equilibrioKey = GlobalKey<EquilibrioBoardViewState>();
  final _rutaKey = GlobalKey<RutaBoardViewState>();
  late final AppLifecycleListener _lifecycle;
  PuzzleWin? _win;
  int _round = 0;

  /// Ya resolvió la del día: se le ofrece una libre.
  bool _alreadySolved = false;

  PuzzleGame get _game => widget.game;
  DateTime get _now => widget.now?.call() ?? DateTime.now();
  GamesStore get _store => GamesStore.instance;

  @override
  void initState() {
    super.initState();
    _setUp();
    _lifecycle = AppLifecycleListener(
      onHide: _clock.stop,
      onShow: () {
        if (_board is EquilibrioBoard && (_board as EquilibrioBoard).moved ||
            _board is RutaBoard && (_board as RutaBoard).moved) {
          if (_win == null) _clock.start();
        }
      },
    );
    _store.load().then((_) {
      if (!mounted) return;
      if (_daily && _store.solvedToday(_game, _now) != null && !_moved) {
        setState(() => _alreadySolved = true);
      }
    });
  }

  void _setUp() {
    final now = _now;
    if (_daily) {
      _board = switch (_game) {
        PuzzleGame.equilibrio => PuzzleSessions.equilibrio(now),
        PuzzleGame.ruta => PuzzleSessions.ruta(now),
      };
      _clock = GameClock(PuzzleSessions.elapsed(_game));
    } else {
      final random = widget.random ?? math.Random();
      _board = switch (_game) {
        PuzzleGame.equilibrio => EquilibrioBoard(
          EquilibrioPuzzle.generate(random),
        ),
        PuzzleGame.ruta => RutaBoard(RutaPuzzle.generate(random)),
      };
      _clock = GameClock();
    }
    if (_moved) _clock.start();
  }

  bool get _moved => switch (_board) {
    final EquilibrioBoard b => b.moved,
    final RutaBoard b => b.moved,
    _ => false,
  };

  bool get _canUndo => switch (_board) {
    final EquilibrioBoard b => b.canUndo,
    final RutaBoard b => b.path.isNotEmpty,
    _ => false,
  };

  @override
  void dispose() {
    _lifecycle.dispose();
    if (_daily && _win == null) {
      PuzzleSessions.keepElapsed(_game, _clock.elapsed);
    }
    super.dispose();
  }

  void _changed() {
    if (_win == null && _moved && !_clock.running) _clock.start();
    setState(() {});
  }

  Future<void> _solved() async {
    _clock.stop();
    final seconds = math.max(1, _clock.seconds);
    final hints = switch (_board) {
      final EquilibrioBoard b => b.hints,
      final RutaBoard b => b.hints,
      _ => 0,
    };
    if (_daily) PuzzleSessions.finish(_game);
    final win = await _store.recordWin(
      _game,
      daily: _daily,
      seconds: seconds,
      hints: hints,
      now: _now,
    );
    if (mounted) setState(() => _win = win);
  }

  void _playFree() {
    setState(() {
      _daily = false;
      _win = null;
      _alreadySolved = false;
      _round++;
      _setUp();
    });
  }

  void _undo() {
    _equilibrioKey.currentState?.undo();
    _rutaKey.currentState?.undo();
  }

  void _hint() {
    _equilibrioKey.currentState?.hint();
    _rutaKey.currentState?.hint();
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_win case final win?) {
      body = PuzzleResultView(
        key: ValueKey('result-$_round'),
        win: win,
        onAgain: _playFree,
        onExit: () => Navigator.of(context).maybePop(),
      );
    } else if (_alreadySolved) {
      body = _AlreadySolved(
        key: const ValueKey('solved'),
        game: _game,
        seconds: _store.solvedToday(_game, _now) ?? 0,
        week: _store.week(_now),
        onFree: _playFree,
      );
    } else {
      body = _play(context);
    }
    final playing = _win == null && !_alreadySolved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: ScreenTitle(
            _game.title,
            subtitle: _daily
                ? 'Partida del día · ${formatDay(_now)}'
                : 'Partida libre',
            trailing: playing ? GameClockPill(clock: _clock) : null,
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
            child: body,
          ),
        ),
      ],
    );
  }

  Widget _play(BuildContext context) {
    final board = switch (_board) {
      final EquilibrioBoard b => EquilibrioBoardView(
        key: _equilibrioKey,
        board: b,
        onChanged: _changed,
        onSolved: _solved,
      ),
      final RutaBoard b => RutaBoardView(
        key: _rutaKey,
        board: b,
        onChanged: _changed,
        onSolved: _solved,
      ),
      _ => const SizedBox.shrink(),
    };
    return SingleChildScrollView(
      key: ValueKey('play-$_round'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              board,
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GameToolButton(
                      icon: LucideIcons.undo2,
                      label: 'Deshacer',
                      onPressed: _canUndo ? _undo : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GameToolButton(
                      icon: LucideIcons.lightbulb,
                      label: 'Pista',
                      onPressed: _hint,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PuzzleRules(game: _game),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cómo se juega, en tres líneas, en su tarjeta blanca.
class PuzzleRules extends StatelessWidget {
  const PuzzleRules({super.key, required this.game});
  final PuzzleGame game;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final rules = switch (game) {
      PuzzleGame.equilibrio => [
        (
          _Glyph.pair(colors.income, colors.negative),
          'Cada fila y cada columna lleva 3 ingresos y 3 gastos.',
        ),
        (
          _Glyph.icon(LucideIcons.ban, colors.negative),
          'Nunca tres iguales seguidos.',
        ),
        (
          _Glyph.ring(scheme.onSurface),
          'Las monedas con borde vienen dadas: esas no cambian.',
        ),
      ],
      PuzzleGame.ruta => [
        (
          _Glyph.number(scheme.onSurface, scheme.surface),
          'Empieza en la 1 y arrastra por casillas vecinas.',
        ),
        (
          _Glyph.icon(LucideIcons.listOrdered, scheme.primary),
          'Recoge las monedas en orden, sin saltarte ninguna.',
        ),
        (
          _Glyph.icon(LucideIcons.grid3x3, scheme.onSurfaceVariant),
          'Pasa por todas las casillas y termina en la última.',
        ),
      ],
    };
    return GameCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cómo se juega',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          for (final (glyph, text) in rules) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(width: 30, child: Center(child: glyph)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph._(this.kind, this.a, [this.b, this.icon]);
  const _Glyph.pair(Color a, Color b) : this._('pair', a, b);
  const _Glyph.icon(IconData icon, Color color)
    : this._('icon', color, null, icon);
  const _Glyph.ring(Color color) : this._('ring', color);
  const _Glyph.number(Color ink, Color paper) : this._('number', ink, paper);

  final String kind;
  final Color a;
  final Color? b;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    Widget dot(Color color, {Border? border, Widget? child}) => Container(
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: border,
      ),
      child: child,
    );
    return switch (kind) {
      'pair' => SizedBox(
        width: 28,
        height: 18,
        child: Stack(
          children: [
            Positioned(left: 0, child: dot(a)),
            Positioned(
              right: 0,
              child: dot(b!, border: Border.all(color: Colors.white, width: 2)),
            ),
          ],
        ),
      ),
      'ring' => dot(
        PistoColors.of(context).income,
        border: Border.all(color: a, width: 2.2),
      ),
      'number' => Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: a, shape: BoxShape.circle),
        child: Text(
          '1',
          style: TextStyle(color: b, fontSize: 11, fontWeight: FontWeight.w800),
        ),
      ),
      _ => Icon(icon, size: 18, color: a),
    };
  }
}

/// La partida de hoy ya está resuelta: la mascota guiña y ofrece una libre.
class _AlreadySolved extends StatelessWidget {
  const _AlreadySolved({
    super.key,
    required this.game,
    required this.seconds,
    required this.week,
    required this.onFree,
  });
  final PuzzleGame game;
  final int seconds;
  final List<bool> week;
  final VoidCallback onFree;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        children: [
          const PistoMascot(pose: MascotPose.wink, size: 140),
          const SizedBox(height: 8),
          Text(
            'Ya resolviste la de hoy',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Te tomó ${formatClock(seconds)}. Mañana hay una nueva; mientras, '
            'puedes jugar las libres que quieras.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          WeekDots(week: week),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onFree,
              child: const Text('Jugar una libre'),
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Volver'),
          ),
        ],
      ),
    );
  }
}
