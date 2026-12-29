import 'package:flutter/material.dart';

import '../motion/motion.dart';
import 'pisto_loading.dart';

/// La pantalla de espera del arranque, puesta encima de Inicio cuando los datos
/// ya llegaron, para que la entrada de la marca no se corte a medias.
///
/// Espera a que la entrada termine (el logotipo armado, las tarjetas asomando)
/// y entonces sale: el logotipo sube y se encoge hasta el del encabezado, las
/// tarjetas suben hacia la billetera y el papel se desvanece sobre Inicio, cuyas
/// tarjetas suben a su sitio. Una vez por apertura, y solo si la entrada llegó
/// a verse; con «reducir animaciones», nunca. No recibe toques: debajo, Inicio
/// ya funciona.
class BootCurtain extends StatefulWidget {
  const BootCurtain({
    super.key,
    required this.logoTarget,
    required this.onDone,
  });

  /// El logo del encabezado de Inicio, adonde viaja el logotipo.
  final GlobalKey logoTarget;
  final VoidCallback onDone;

  static const exitDuration = Duration(milliseconds: 760);

  /// Las pruebas la apagan (ver flutter_test_config.dart) para no esperar la
  /// entrada en cada pantalla; la suya la vuelve a encender.
  static bool enabled = true;
  static bool _used = false;

  /// Mientras la cortina tapa Inicio: lo que entra con animación (las
  /// tarjetas de la billetera) espera a que se abra.
  static final holding = ValueNotifier<bool>(false);

  /// Mientras la cortina sigue en pantalla, aunque ya deje ver Inicio: lo que
  /// se anuncia encima (el saludo de temporada) espera a que se haya ido.
  static final showing = ValueNotifier<bool>(false);

  /// Si toca ponerla ahora. Se reserva: no vuelve a salir en esta apertura.
  static bool claim(BuildContext context) {
    if (!enabled || _used || !PistoBrandIntro.shown || reduceMotion(context)) {
      return false;
    }
    _used = true;
    holding.value = true;
    showing.value = true;
    return true;
  }

  /// Tras iniciar sesión la app se abre de nuevo: vuelve a tocar.
  static void again() => _used = false;

  @visibleForTesting
  static void reset() {
    _used = false;
    holding.value = false;
    showing.value = false;
  }

  @override
  State<BootCurtain> createState() => _BootCurtainState();
}

class _BootCurtainState extends State<BootCurtain>
    with SingleTickerProviderStateMixin {
  late final _exit = AnimationController(
    vsync: this,
    duration: BootCurtain.exitDuration,
  );

  @override
  void initState() {
    super.initState();
    _exit
      ..addListener(() {
        // Inicio empieza a entrar cuando el papel ya deja verlo.
        if (_exit.value >= .3 && BootCurtain.holding.value) {
          BootCurtain.holding.value = false;
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      });
    PistoBrandIntro.progress.addListener(_maybeLeave);
    // Un cuadro después: Inicio ya está pintado debajo y se puede medir.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLeave());
  }

  void _maybeLeave() {
    if (!mounted || _exit.isAnimating || _exit.value > 0) return;
    if (PistoBrandIntro.progress.value < 1) return;
    PistoBrandIntro.progress.removeListener(_maybeLeave);
    _exit.forward();
  }

  @override
  void dispose() {
    PistoBrandIntro.progress.removeListener(_maybeLeave);
    BootCurtain.holding.value = false;
    // Al acabar el cuadro: quien escucha puede reconstruirse.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => BootCurtain.showing.value = false,
    );
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: _exit,
      // Mientras la cortina aún tapa Inicio, los toques no llegan a lo que no
      // se ve; ya medio transparente, Inicio responde.
      builder: (context, child) => AbsorbPointer(
        absorbing: _exit.value < .5,
        child: Opacity(
          opacity: 1 - const Interval(.5, 1).transform(_exit.value),
          child: child,
        ),
      ),
      child: PistoLoadingView(exit: _exit, logoTarget: widget.logoTarget),
    ),
  );
}
