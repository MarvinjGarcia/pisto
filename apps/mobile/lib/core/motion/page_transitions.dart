import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

import 'motion.dart';

/// Transición de las pantallas que se abren encima (Cuentas, Categorías,
/// Configuración…): un eje compartido horizontal, el patrón de movimiento de
/// Material para ir «hacia adelante» en la jerarquía. Con «reducir animaciones»
/// la pantalla aparece sin movimiento.
class PistoPageTransitionsBuilder extends PageTransitionsBuilder {
  const PistoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => reduceMotion(context)
      ? child
      : SharedAxisPageTransitionsBuilder(
          transitionType: SharedAxisTransitionType.horizontal,
          // La transición se construye fuera del tema capturado de la ruta.
          // Fijar aquí el fondo evita que su contexto interno use el claro.
          fillColor: Theme.of(context).scaffoldBackgroundColor,
        ).buildTransitions<T>(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        );
}

/// Aparición suave de la pestaña que se elige (fundido corto). Con «reducir
/// animaciones» no hay fundido. Se reinicia cada vez que cambia [tabKey].
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.tabKey, required this.child});
  final Object tabKey;
  final Widget child;
  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PistoMotion.standard,
    value: 1,
  );

  @override
  void didUpdateWidget(covariant TabFade old) {
    super.didUpdateWidget(old);
    if (old.tabKey != widget.tabKey && !reduceMotion(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: CurvedAnimation(parent: _controller, curve: PistoMotion.curve),
    child: widget.child,
  );
}
