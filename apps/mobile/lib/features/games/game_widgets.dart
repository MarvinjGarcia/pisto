import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/waking.dart';
import 'game_clock.dart';
import '../../core/widgets/pressable.dart';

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

/// La tinta que mejor se lee sobre [fill]: en oscuro el verde y el rojo son
/// claros, y el blanco no se distinguía encima.
Color inkOn(BuildContext context, Color fill) {
  final scheme = Theme.of(context).colorScheme;
  double contrast(Color ink) {
    final a = ink.computeLuminance(), b = fill.computeLuminance();
    return (math.max(a, b) + .05) / (math.min(a, b) + .05);
  }

  return [
    Colors.white,
    scheme.surface,
    scheme.onSurface,
  ].reduce((a, b) => contrast(b) > contrast(a) ? b : a);
}

/// Qué clase de frase va bajo el tablero.
enum GameTone { help, error, hint }

/// La frase bajo el tablero: cómo se juega, qué está mal o qué dice la pista.
/// Reserva el alto de dos renglones para que los botones no se muevan al cambiar.
class GameMessage extends StatelessWidget {
  const GameMessage(
    this.text, {
    super.key,
    this.tone = GameTone.help,
    this.compact = false,
  });
  final String text;
  final GameTone tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final negative = PistoColors.of(context).negative;
    final (Color ink, Color? fill, IconData? icon) = switch (tone) {
      GameTone.help => (scheme.onSurfaceVariant, null, null),
      GameTone.error => (
        negative,
        negative.withValues(alpha: .1),
        LucideIcons.circleAlert,
      ),
      GameTone.hint => (
        scheme.onSurface,
        scheme.primary.withValues(alpha: .22),
        LucideIcons.lightbulb,
      ),
    };
    final style = theme.textTheme.labelLarge?.copyWith(
      color: ink,
      height: 1.3,
      fontWeight: tone == GameTone.help ? FontWeight.w600 : FontWeight.w700,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 48 : 56),
      child: Center(
        child: AnimatedSwitcher(
          duration: motionDuration(context, PistoMotion.fast),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, .2),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: Semantics(
            // La cuenta de casillas cambia a cada paso: sin fundido.
            key: ValueKey(tone == GameTone.help ? tone : (tone, text)),
            liveRegion: tone != GameTone.help,
            child: fill == null
                ? Text(text, textAlign: TextAlign.center, style: style)
                : Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 18, color: ink),
                        const SizedBox(width: 9),
                        Flexible(child: Text(text, style: style)),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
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
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        child: _surface(context, theme, scheme, enabled),
      ),
    );
  }

  Widget _surface(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    bool enabled,
  ) {
    return Sinks(
      child: Material(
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
  const WeekDots({
    super.key,
    required this.week,
    required this.today,
    this.size = 36,
  });
  final List<bool> week;

  /// Qué día es hoy (0 = lunes).
  final int today;
  final double size;

  static const _days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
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
