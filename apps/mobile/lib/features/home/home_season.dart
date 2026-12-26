import 'package:flutter/material.dart';

import '../../core/brand/pisto_logo.dart';
import '../../core/brand/season_decor.dart';
import '../../core/motion/motion.dart';

/// El adorno de la temporada en Inicio, a la derecha del total: copos en
/// Navidad, banderines en septiembre y un sol en verano. Va detrás de la cifra,
/// entra una sola vez y se queda quieto. Fuera de temporada no hay nada.
class HomeSeason extends StatelessWidget {
  const HomeSeason({super.key});

  static const size = Size(148, 96);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final season = theme.extension<PistoBrandSeason>()?.id;
    if (!SeasonDecor.decorates(season)) return const SizedBox.shrink();
    final (ink, strength) = switch (season) {
      'navidad' => (const Color(0xFF7FA3C8), 2.6),
      'verano' => (scheme.primary, 2.2),
      _ => (scheme.onSurfaceVariant, 1.4),
    };
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(season),
        tween: Tween(begin: 0, end: 1),
        duration: motionDuration(context, const Duration(milliseconds: 1100)),
        builder: (context, t, _) => CustomPaint(
          size: size,
          painter: SeasonDecor(
            season: season,
            ink: ink,
            progress: t,
            strength: strength,
          ),
        ),
      ),
    );
  }
}
