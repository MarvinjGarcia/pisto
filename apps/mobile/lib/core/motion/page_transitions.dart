import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../widgets/pressable.dart';
import '../widgets/row_card.dart' show cardColor;
import 'motion.dart';

/// Transición de las pantallas que se abren encima (Mi perfil, Apariencia, un
/// movimiento…): la nueva **entra desde la derecha cruzando toda la pantalla**
/// y cubre a la anterior, que se aparta hacia la izquierda y se oscurece un
/// poco. Al volver, lo mismo al revés. La anterior sigue pintada hasta que la
/// nueva la cubre, así que no hay un instante vacío entre las dos. Con
/// «reducir animaciones» la pantalla aparece sin movimiento.
class PistoPageTransitionsBuilder extends PageTransitionsBuilder {
  const PistoPageTransitionsBuilder();

  /// Cuánto se aparta la que queda debajo (en anchos de pantalla) y cuánto se
  /// oscurece.
  static const giveWay = .28, dim = .1;

  @override
  Duration get transitionDuration => PistoMotion.travelDuration;

  @override
  Duration get reverseTransitionDuration => PistoMotion.travelBack;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion(context)) return child;
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final enter = PistoMotion.travelled(animation);
        final leave = PistoMotion.travelled(secondaryAnimation);
        return FractionalTranslation(
          translation: Offset((1 - enter) - giveWay * leave, 0),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: dim * leave),
            ),
            child: child,
          ),
        );
      },
    );
  }
}

/// Una pantalla que nace de la tarjeta que se tocó: la tarjeta crece hasta
/// ocupar la pantalla y, al volver, se encoge hasta su sitio. Lo de debajo no
/// se mueve. Con «reducir animaciones» aparece sin más.
class GrowPageRoute<T> extends MaterialPageRoute<T> {
  GrowPageRoute({
    required super.builder,
    required this.origin,
    this.radius = 24,
    super.settings,
  });

  /// Dónde está la tarjeta, en coordenadas de la pantalla.
  final Rect origin;
  final double radius;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 520);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 400);

  /// La pantalla de debajo se queda quieta mientras esta crece.
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Lo que se abra encima de esta sí la aparta, como a cualquier otra.
    final page = const PistoPageTransitionsBuilder().buildTransitions<T>(
      this,
      context,
      kAlwaysCompleteAnimation,
      secondaryAnimation,
      child,
    );
    if (reduceMotion(context)) return page;
    return _Grow(
      animation: animation,
      origin: origin,
      radius: radius,
      card: cardColor(context),
      paper: Theme.of(context).scaffoldBackgroundColor,
      child: page,
    );
  }
}

/// La ruta para abrir una pantalla encima: si se acaba de apretar una tarjeta
/// de las que crecen ([PressOrigin]), nace de ella; si no, entra de lado.
MaterialPageRoute<T> pistoPageRoute<T>(WidgetBuilder builder) =>
    switch (PressOrigin.take()) {
      (final origin, final radius)? => GrowPageRoute<T>(
        builder: builder,
        origin: origin,
        radius: radius,
      ),
      null => MaterialPageRoute<T>(builder: builder),
    };

class _Grow extends StatelessWidget {
  const _Grow({
    required this.animation,
    required this.origin,
    required this.radius,
    required this.card,
    required this.paper,
    required this.child,
  });
  final Animation<double> animation;
  final Rect origin;
  final double radius;
  final Color card, paper;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      // La pantalla se compone una vez, a su tamaño: al crecer solo se escala.
      final page = SizedBox.fromSize(
        size: size,
        child: FadeTransition(
          opacity: animation.drive(
            CurveTween(curve: const Interval(.12, .55, curve: Curves.easeOut)),
          ),
          child: child,
        ),
      );
      return AnimatedBuilder(
        animation: animation,
        child: page,
        builder: (context, page) {
          final t = PistoMotion.travelled(animation);
          final rect = Rect.lerp(origin, Offset.zero & size, t)!;
          return Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    lerpDouble(radius, 0, t)!,
                  ),
                  child: ColoredBox(
                    // Empieza siendo la tarjeta y acaba siendo la página. Al
                    // nacer (y al volver) se funde con la tarjeta de verdad:
                    // así no se ve una tarjeta en blanco.
                    color: Color.lerp(
                      card,
                      paper,
                      const Interval(0, .5).transform(t),
                    )!.withValues(alpha: const Interval(0, .1).transform(t)),
                    child: FittedBox(
                      fit: BoxFit.fitWidth,
                      alignment: Alignment.topCenter,
                      child: page,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Las pestañas del pie, como páginas una al lado de otra: la que se elige
/// **entra desde su lado** (la derecha si está más a la derecha en la barra)
/// cruzando toda la pantalla mientras la anterior sale por el otro. Van pegadas,
/// así que nunca hay un cuadro en blanco ni dos contenidos encimados. Las demás
/// siguen vivas pero ocultas, sin pintar ni animar, y tampoco se rehacen: se
/// ponen al día al volver a verlas. Con «reducir animaciones» se cambia sin más.
class TabSwitcher<T extends Object> extends StatefulWidget {
  const TabSwitcher({
    super.key,
    required this.current,
    required this.order,
    required this.pages,
  });
  final T current;

  /// Todas las pestañas, en el orden de la barra: de ahí sale el lado.
  final List<T> order;

  /// Las que ya se abrieron.
  final Map<T, Widget> pages;

  static const duration = Duration(milliseconds: 420);

  @override
  State<TabSwitcher<T>> createState() => _TabSwitcherState<T>();
}

class _TabSwitcherState<T extends Object> extends State<TabSwitcher<T>>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && _from != null) {
        setState(() => _from = null);
      }
    });

  /// La que se está yendo, mientras dura el cambio.
  T? _from;
  double _side = 1;

  /// Cada pestaña tal como se dibujó la última vez que se vio.
  final _kept = <T, Widget>{};

  /// Una pestaña oculta se queda como estaba: rehacerla cada vez que cambia
  /// algo fuera cuesta lo mismo que una visible y no se ve. Con otra clave (otro
  /// espacio, otro filtro) sí se cambia, porque es otra pantalla.
  Widget _pageFor(T tab, Widget page) {
    final visible = tab == widget.current || tab == _from;
    final kept = _kept[tab];
    if (!visible && kept != null && Widget.canUpdate(kept, page)) return kept;
    return _kept[tab] = page;
  }

  @override
  void didUpdateWidget(covariant TabSwitcher<T> old) {
    super.didUpdateWidget(old);
    if (old.current == widget.current) return;
    if (reduceMotion(context) || !widget.pages.containsKey(old.current)) {
      _from = null;
      _controller.value = 1;
      return;
    }
    _from = old.current;
    _side =
        widget.order.indexOf(widget.current) < widget.order.indexOf(old.current)
        ? -1
        : 1;
    _controller
      ..duration = motionDuration(context, TabSwitcher.duration)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _kept.removeWhere((tab, _) => !widget.pages.containsKey(tab));
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final MapEntry(key: tab, value: page) in widget.pages.entries)
          _layer(tab, _pageFor(tab, page)),
      ],
    );
  }

  Widget _layer(T tab, Widget page) {
    final entering = tab == widget.current;
    final leaving = !entering && tab == _from;
    return Offstage(
      key: ValueKey(tab),
      offstage: !entering && !leaving,
      child: TickerMode(
        enabled: entering,
        child: IgnorePointer(
          ignoring: leaving,
          child: ExcludeSemantics(
            excluding: leaving,
            child: AnimatedBuilder(
              animation: _controller,
              child: page,
              builder: (context, page) {
                // Solo se desplazan (sin fundidos): es lo que menos cuesta
                // pintar y lo que mejor se ve.
                final moved = PistoMotion.travel.transform(_controller.value);
                final dx = entering
                    ? _side * (1 - moved)
                    : leaving
                    ? -_side * moved
                    : 0.0;
                return FractionalTranslation(
                  translation: Offset(dx, 0),
                  child: page,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
