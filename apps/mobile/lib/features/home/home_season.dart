import 'package:flutter/material.dart';

import '../../core/brand/boot_curtain.dart';
import '../../core/brand/pisto_logo.dart';
import '../../core/brand/season_scene.dart';
import '../../core/motion/motion.dart';

/// La escena de la temporada en Inicio, a la derecha del total y detrás de él.
/// Entra una sola vez, cuando ya se abrió la cortina del arranque, y se queda
/// quieta. Es un adorno: ni se toca ni se lee. Fuera de temporada no hay nada.
///
/// Ocupa lo que le den; dónde va y cuándo cabe lo decide Inicio.
class HomeSeason extends StatelessWidget {
  const HomeSeason({super.key});

  @override
  Widget build(BuildContext context) {
    final season = Theme.of(context).extension<PistoBrandSeason>()?.id;
    if (!SeasonScene.draws(season)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        // Otra temporada (en Apariencia) vuelve a entrar.
        child: _Scene(key: ValueKey(season), season: season!),
      ),
    );
  }
}

class _Scene extends StatefulWidget {
  const _Scene({super.key, required this.season});
  final String season;

  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> with SingleTickerProviderStateMixin {
  late final _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );

  void _start() {
    if (!mounted || BootCurtain.holding.value) return;
    BootCurtain.holding.removeListener(_start);
    if (_entry.value == 0 && !_entry.isAnimating) _entry.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    BootCurtain.holding.removeListener(_start);
    if (reduceMotion(context)) {
      _entry.value = 1;
    } else if (BootCurtain.holding.value) {
      BootCurtain.holding.addListener(_start);
    } else {
      _start();
    }
  }

  @override
  void dispose() {
    BootCurtain.holding.removeListener(_start);
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _entry,
      builder: (context, _) => CustomPaint(
        size: Size.infinite,
        painter: SeasonScene(
          season: widget.season,
          dark: dark,
          progress: _entry.value,
        ),
      ),
    );
  }
}
