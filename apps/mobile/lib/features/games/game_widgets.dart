import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/mascot/mascot.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/waking.dart';
import 'games_store.dart';

/// m:ss
String formatClock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// El reloj de una partida: corre solo mientras se juega y puede empezar con
/// el tiempo que ya se llevaba.
class GameClock {
  GameClock([this._base = Duration.zero]);
  Duration _base;
  final _watch = Stopwatch();

  Duration get elapsed => _base + _watch.elapsed;
  int get seconds => elapsed.inSeconds;
  bool get running => _watch.isRunning;

  void start() => _watch.start();
  void stop() => _watch.stop();
  void reset() {
    _watch
      ..stop()
      ..reset();
    _base = Duration.zero;
  }
}

/// El reloj en una píldora blanca; se actualiza cada segundo.
class GameClockPill extends StatefulWidget {
  const GameClockPill({super.key, required this.clock});
  final GameClock clock;

  @override
  State<GameClockPill> createState() => _GameClockPillState();
}

class _GameClockPillState extends State<GameClockPill> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      label: 'Tiempo ${formatClock(widget.clock.seconds)}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
        decoration: BoxDecoration(
          color: gameCardColor(context),
          borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.clock, size: 15, color: scheme.onSurfaceVariant),
            const SizedBox(width: 5),
            Text(
              formatClock(widget.clock.seconds),
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// El blanco de las tarjetas (un tono más claro que el fondo en oscuro).
Color gameCardColor(BuildContext context) {
  final theme = Theme.of(context);
  return theme.brightness == Brightness.dark
      ? theme.colorScheme.surfaceContainerHigh
      : theme.colorScheme.surfaceContainerLowest;
}

/// La tarjeta blanca de los juegos (el tablero, las reglas, los datos).
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 24,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Material(
    color: gameCardColor(context),
    borderRadius: BorderRadius.circular(radius),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

/// «Deshacer» o «Pista»: botón blanco con icono, del mismo ancho que su par.
class GameToolButton extends StatelessWidget {
  const GameToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onPressed != null;
    return Material(
      color: gameCardColor(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed == null
            ? null
            : () {
                Haptics.selection();
                onPressed!();
              },
        child: AnimatedOpacity(
          opacity: enabled ? 1 : .4,
          duration: motionDuration(context, PistoMotion.fast),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: scheme.onSurface),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo que se ve al resolver: la mascota celebra, el tiempo, la racha y la
/// semana, y jugar otra (libre) o volver.
class PuzzleResultView extends StatelessWidget {
  const PuzzleResultView({
    super.key,
    required this.win,
    required this.onAgain,
    required this.onExit,
    this.exitLabel = 'Volver',
  });
  final PuzzleWin win;
  final VoidCallback onAgain, onExit;
  final String exitLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final record = win.hints == 0 && win.previousBest != null && win.record;
    // Con pistas no cuenta como mejor tiempo.
    final best = win.hints == 0 && win.record ? win.seconds : win.previousBest;
    Widget enter(int index, Widget child) =>
        GameRise(index: index, child: child);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Semantics(
        liveRegion: true,
        child: Column(
          children: [
            const PistoMascot(pose: MascotPose.celebrate, size: 168),
            enter(
              0,
              Text(
                win.game.cheer,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.5,
                ),
              ),
            ),
            const SizedBox(height: 4),
            enter(
              1,
              Text.rich(
                TextSpan(
                  text: win.daily
                      ? 'Resolviste la partida del día en '
                      : 'Partida libre resuelta en ',
                  children: [
                    TextSpan(
                      text: formatClock(win.seconds),
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: muted),
              ),
            ),
            if (record) ...[
              const SizedBox(height: 10),
              enter(
                2,
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
                  ),
                  child: Text(
                    '¡Nuevo récord!',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                for (final (i, (value, label, flame)) in [
                  (
                    '${win.streak}',
                    win.streak == 1 ? 'día' : 'días seguidos',
                    true,
                  ),
                  (
                    best == null ? '—' : formatClock(best),
                    'tu mejor tiempo',
                    false,
                  ),
                  ('${win.hints}', win.hints == 1 ? 'pista' : 'pistas', false),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: enter(
                      3 + i,
                      GameCard(
                        radius: 18,
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 6,
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (flame) ...[
                                  Icon(
                                    LucideIcons.flame,
                                    size: 18,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 3),
                                ],
                                Text(
                                  value,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 18),
            WeekDots(week: win.week),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onAgain,
                child: const Text('Jugar otra (libre)'),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: onExit, child: Text(exitLabel)),
            if (win.daily)
              Text(
                'Mañana hay una nueva.',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Sube y aparece, uno tras otro (con «reducir animaciones», ya está).
class GameRise extends StatelessWidget {
  const GameRise({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final delay = .12 + index * .07;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: motionDuration(context, const Duration(milliseconds: 1100)),
      builder: (context, t, child) {
        final local = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
        final eased = PistoMotion.spring.transform(local);
        return Opacity(
          opacity: Curves.easeOut.transform(local),
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - eased)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Los siete días de esta semana (de lunes a domingo); los jugados se
/// encienden uno tras otro y hoy lleva un aro.
class WeekDots extends StatelessWidget {
  const WeekDots({super.key, required this.week, this.size = 36});
  final List<bool> week;
  final double size;

  static const _days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now().weekday - 1;
    return Semantics(
      label: 'Esta semana: ${week.where((d) => d).length} de 7 días',
      excludeSemantics: true,
      // En pantallas angostas los días se achican para caber en una fila.
      child: LayoutBuilder(
        builder: (context, box) {
          final dot = box.maxWidth.isFinite
              ? (box.maxWidth / 7 / 1.25).clamp(20.0, size)
              : size;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 7; i++)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: dot / 9),
                  child: _DayDot(
                    label: _days[i],
                    on: week[i],
                    today: i == today,
                    delay: i,
                    size: dot,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Un día de la semana: se enciende (con un pequeño salto) si se jugó.
class _DayDot extends StatelessWidget {
  const _DayDot({
    required this.label,
    required this.on,
    required this.today,
    required this.delay,
    required this.size,
  });
  final String label;
  final bool on, today;
  final int delay;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final still = reduceMotion(context);
    final start = .35 + delay * .07;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: motionDuration(context, const Duration(milliseconds: 1500)),
      builder: (context, t, _) {
        final local = ((t - start) / .25).clamp(0.0, 1.0);
        final lit = on && local > 0;
        final pop = on ? PistoMotion.spring.transform(local) : 1.0;
        return Transform.scale(
          scale: on ? .8 + .2 * pop : 1,
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: lit
                  ? Color.lerp(
                      scheme.surfaceContainerHighest,
                      scheme.primary,
                      local,
                    )
                  : scheme.surfaceContainerHighest,
              shape: BoxShape.circle,
              border: today
                  ? Border.all(color: scheme.onSurface, width: 2.5)
                  : null,
            ),
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: lit && local > .5
                    ? scheme.onPrimary
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Cómo va el servidor mientras se juega. Cuando contesta lo dice una vez
/// (con un toque háptico) y ofrece volver; no saca a nadie de la partida.
class ServerStatusBanner extends StatefulWidget {
  const ServerStatusBanner({super.key, required this.warmup});
  final ServerWarmup warmup;

  @override
  State<ServerStatusBanner> createState() => _ServerStatusBannerState();
}

class _ServerStatusBannerState extends State<ServerStatusBanner> {
  late bool _ready = !widget.warmup.sleeping;

  @override
  void initState() {
    super.initState();
    widget.warmup.addListener(_changed);
  }

  @override
  void dispose() {
    widget.warmup.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final ready = !widget.warmup.sleeping;
    if (ready && !_ready) Haptics.saved();
    setState(() => _ready = ready);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final ready = _ready;
    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: motionDuration(context, PistoMotion.standard),
        curve: PistoMotion.curve,
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: ready
              ? Color.alphaBlend(
                  colors.income.withValues(alpha: .12),
                  scheme.surfaceContainerLowest,
                )
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(
              ready ? LucideIcons.circleCheckBig : LucideIcons.cloudSync,
              size: 20,
              color: ready ? colors.income : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                ready
                    ? 'Pisto ya está listo.'
                    : '${widget.warmup.offline ? WakingText.offline : WakingText.asleep}. '
                          'Te avisamos aquí.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: ready ? scheme.onSurface : scheme.onSurfaceVariant,
                  fontWeight: ready ? FontWeight.w600 : null,
                ),
              ),
            ),
            if (ready)
              TextButton(
                // Desde un juego abierto desde Juegos, de vuelta hasta la app.
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                child: const Text('Volver a Pisto'),
              ),
          ],
        ),
      ),
    );
  }
}
