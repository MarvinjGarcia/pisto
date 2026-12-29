import 'dart:async';

import 'package:flutter/material.dart';

import '../api/server_warmup.dart';
import '../motion/motion.dart';
import 'pisto_loading.dart';

/// La pantalla de espera del arranque, puesta encima de Inicio cuando los datos
/// ya llegaron, para que la entrada de la marca no se corte a medias.
///
/// Espera a que la entrada termine (el logotipo armado, las tarjetas asomando)
/// y entonces sale: el logotipo sube y se encoge hasta el del encabezado, las
/// tarjetas suben hacia la billetera y el papel se desvanece sobre Inicio, cuyas
/// tarjetas suben a su sitio. Una vez por apertura, y solo si la entrada llegó
/// a verse; con «reducir animaciones», nunca.
///
/// Si el servidor aún no contesta ([waiting]) no sale: se queda a pantalla
/// completa y cuenta la espera, con «Jugar mientras» y «Ver lo guardado». Al
/// contestar lo celebra un momento y se va. Con [returning] es esa misma espera
/// cuando el servidor se durmió con la app ya abierta: entra fundiéndose.
class BootCurtain extends StatefulWidget {
  const BootCurtain({
    super.key,
    required this.logoTarget,
    required this.onDone,
    this.waiting = false,
    this.returning = false,
    this.onPlay,
    this.onPeek,
    this.warmup,
  });

  /// El logo del encabezado de Inicio, adonde viaja el logotipo.
  final GlobalKey logoTarget;
  final VoidCallback onDone;

  /// El servidor aún no contesta: la cortina se queda hasta que lo haga (o
  /// hasta que se pida ver lo guardado) y deja tocar sus botones.
  final bool waiting;

  /// Se pone sobre la app que ya se estaba usando.
  final bool returning;

  /// «Jugar mientras» y «Ver lo guardado», en la espera.
  final VoidCallback? onPlay, onPeek;

  /// Por omisión, el de la app.
  final ServerWarmup? warmup;

  static const exitDuration = Duration(milliseconds: 760);

  /// Lo que se deja ver el «¡Listo!» antes de salir, tras una espera larga.
  static const cheer = Duration(milliseconds: 900);

  /// Detenida este tiempo, la espera ya es larga: se cuenta en grande y, al
  /// terminar, se celebra. Una más corta sale sin más.
  static const _long = Duration(seconds: 2);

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
  ///
  /// Con «reducir animaciones» no hay entrada que terminar, así que solo se
  /// pone si hay que esperar al servidor ([waiting]): la pantalla de carga
  /// sigue en vez de enseñar Inicio un momento antes de la espera.
  static bool claim(BuildContext context, {bool waiting = false}) {
    if (!enabled || _used || !PistoBrandIntro.shown) return false;
    if (reduceMotion(context) && !waiting) return false;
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
    with TickerProviderStateMixin {
  late final _exit = AnimationController(
    vsync: this,
    duration: BootCurtain.exitDuration,
  );

  /// Sobre la app ya abierta entra fundiéndose; en el arranque ya está puesta.
  late final _enter = AnimationController(
    vsync: this,
    duration: PistoMotion.slow,
    value: widget.returning ? 0 : 1,
  );

  /// Ya se decidió salir (quizá aún se celebra).
  bool _leaving = false;

  /// La espera duró lo bastante para haberse contado.
  bool _waitedLong = false;

  /// Alguna vez se detuvo a esperar al servidor.
  bool _waited = false;
  Timer? _holdTimer, _cheerTimer;

  ServerWarmup get _warmup => widget.warmup ?? ServerWarmup.instance;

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.returning) BootCurtain.showing.value = true;
      _maybeLeave();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enter.duration = motionDuration(context, PistoMotion.slow);
    _exit.duration = motionDuration(context, BootCurtain.exitDuration);
    if (_enter.value < 1 && !_enter.isAnimating) _enter.forward();
  }

  @override
  void didUpdateWidget(BootCurtain old) {
    super.didUpdateWidget(old);
    if (old.waiting == widget.waiting) return;
    // Después del cuadro: salir avisa a quien la puso, que se está construyendo.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLeave());
  }

  void _maybeLeave() {
    if (!mounted || _leaving) return;
    if (widget.waiting) {
      _waited = true;
      _holdTimer ??= Timer(BootCurtain._long, () {
        if (mounted) setState(() => _waitedLong = true);
      });
      return;
    }
    if (!widget.returning && PistoBrandIntro.progress.value < 1) return;
    PistoBrandIntro.progress.removeListener(_maybeLeave);
    _holdTimer?.cancel();
    setState(() => _leaving = true);
    // Tras una espera larga, el «¡Listo!» se deja ver antes de abrir. Si se
    // pidió ver lo guardado, el servidor sigue dormido: no hay qué celebrar.
    final pause = _waitedLong && _warmup.awake
        ? motionDuration(context, BootCurtain.cheer)
        : Duration.zero;
    if (pause == Duration.zero) {
      _exit.forward();
    } else {
      _cheerTimer = Timer(pause, () {
        if (mounted) _exit.forward();
      });
    }
  }

  @override
  void dispose() {
    PistoBrandIntro.progress.removeListener(_maybeLeave);
    _holdTimer?.cancel();
    _cheerTimer?.cancel();
    BootCurtain.holding.value = false;
    // Al acabar el cuadro: quien escucha puede reconstruirse.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => BootCurtain.showing.value = false,
    );
    _exit.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // En la espera hay algo que leer y que tocar; de paso, nada.
    final held = widget.waiting && !_leaving;
    // Sin espera es la cortina de siempre: si en la primera carga se estaba
    // jugando, la partida sigue a la vista mientras se abre.
    final waited = _waited || widget.waiting;
    return ExcludeSemantics(
      excluding: !held,
      child: AnimatedBuilder(
        animation: Listenable.merge([_exit, _enter]),
        // Mientras la cortina aún tapa Inicio, los toques no llegan a lo que no
        // se ve; ya medio transparente, Inicio responde.
        builder: (context, child) => IgnorePointer(
          ignoring: _exit.value >= .5,
          child: AbsorbPointer(
            absorbing: !held,
            child: Opacity(
              opacity:
                  PistoMotion.curve.transform(_enter.value) *
                  (1 - const Interval(.5, 1).transform(_exit.value)),
              child: child,
            ),
          ),
        ),
        child: PistoLoadingView(
          exit: _exit,
          logoTarget: widget.logoTarget,
          warmup: widget.warmup,
          // Sobre la app abierta no hay arranque que esperar: es la espera. En
          // el arranque lo es cuando la cortina ya lleva un rato detenida.
          slow: widget.returning || _waitedLong,
          returning: widget.returning,
          onPlay: waited ? widget.onPlay : null,
          onPeek: waited ? widget.onPeek : null,
        ),
      ),
    );
  }
}
