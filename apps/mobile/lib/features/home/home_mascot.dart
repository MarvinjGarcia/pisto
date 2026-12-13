import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/brand/pisto_logo.dart';
import '../../core/brand/season_decor.dart';
import '../../core/mascot/mascot.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/tokens.g.dart';

/// La mascota en Inicio, sentada sobre la billetera junto al total. Su pose
/// sigue lo que pasa (duerme con los saldos ocultos, piensa si el mes va en
/// rojo, saluda si no) y en temporada lleva su accesorio, con el adorno de la
/// temporada alrededor. Al tocarla repite su gesto y dice [line] en un globo
/// que se va solo.
///
/// Sin mascota queda solo el adorno de la temporada (si hay).
class HomeMascot extends StatefulWidget {
  const HomeMascot({
    super.key,
    required this.pose,
    required this.line,
    this.size = 84,
  });

  final MascotPose pose;
  final String line;
  final double size;

  /// Lo que dice al tocarla en temporada.
  static String? seasonGreeting(String? season) => switch (season) {
    'navidad' => '¡Felices fiestas! Que el aguinaldo rinda.',
    'patrio' => '¡Feliz mes de la patria!',
    'verano' => '¡Feliz verano! Que no se derrita el pisto.',
    _ => null,
  };

  @override
  State<HomeMascot> createState() => _HomeMascotState();
}

class _HomeMascotState extends State<HomeMascot> {
  int _replay = 0;
  bool _talking = false;
  Timer? _quiet;

  @override
  void dispose() {
    _quiet?.cancel();
    super.dispose();
  }

  void _tap() {
    Haptics.selection();
    setState(() {
      _replay++;
      _talking = true;
    });
    _quiet?.cancel();
    _quiet = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _talking = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final season = theme.extension<PistoBrandSeason>()?.id;
    final size = widget.size;
    final decor = SeasonDecor.decorates(season);
    final (ink, strength) = switch (season) {
      'navidad' => (const Color(0xFF7FA3C8), 2.6),
      'verano' => (scheme.primary, 2.2),
      _ => (scheme.onSurfaceVariant, 1.4),
    };
    return ListenableBuilder(
      listenable: MascotStore.instance,
      builder: (context, _) {
        final kind = MascotStore.instance.kind;
        if (kind == null && !decor) return const SizedBox.shrink();
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (decor)
                Positioned(
                  left: -size * .7,
                  right: -6,
                  top: -size * .35,
                  bottom: size * .2,
                  child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(season),
                      tween: Tween(begin: 0, end: 1),
                      duration: motionDuration(
                        context,
                        const Duration(milliseconds: 1100),
                      ),
                      builder: (context, t, _) => CustomPaint(
                        painter: SeasonDecor(
                          season: season,
                          ink: ink,
                          progress: t,
                          strength: strength,
                        ),
                      ),
                    ),
                  ),
                ),
              if (kind != null)
                Positioned.fill(
                  child: Semantics(
                    button: true,
                    label: '${kind.label}. ${widget.line}',
                    excludeSemantics: true,
                    onTap: _tap,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _tap,
                      child: PistoMascot(
                        key: ValueKey('home-mascot-$_replay-${widget.pose}'),
                        pose: widget.pose,
                        size: size,
                      ),
                    ),
                  ),
                ),
              if (kind != null)
                Positioned(
                  right: size - 10,
                  bottom: size * .5,
                  child: IgnorePointer(
                    ignoring: !_talking,
                    child: AnimatedOpacity(
                      opacity: _talking ? 1 : 0,
                      duration: motionDuration(context, PistoMotion.fast),
                      child: AnimatedScale(
                        scale: _talking ? 1 : .9,
                        alignment: Alignment.bottomRight,
                        duration: motionDuration(context, PistoMotion.fast),
                        curve: PistoMotion.curve,
                        child: _Bubble(text: widget.line),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// El globo de diálogo: tarjeta blanca con la punta hacia la mascota.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final fill = dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLowest;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 210),
      child: CustomPaint(
        painter: _BubblePainter(fill: fill, line: scheme.outlineVariant),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 18, 10),
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.fill, required this.line});
  final Color fill;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    const tail = 8.0;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width - tail, size.height),
      const Radius.circular(14),
    );
    final y = size.height - 16;
    final path = Path()
      ..addRRect(body)
      ..moveTo(size.width - tail - 1, y - 7)
      ..lineTo(size.width, y + 4)
      ..lineTo(size.width - tail - 1, y + 3)
      ..close();
    canvas.drawShadow(
      path,
      PistoTokens.brandInk.withValues(alpha: .5),
      4,
      false,
    );
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.fill != fill || old.line != line;
}
