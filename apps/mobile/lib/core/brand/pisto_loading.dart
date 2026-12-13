import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/server_warmup.dart';
import '../mascot/mascot.dart';
import '../motion/motion.dart';
import '../theme/tokens.g.dart';
import '../widgets/pisto_loader.dart';
import 'junta_pisto.dart';
import 'pisto_logo.dart';

/// Entrada de la marca. No es un temporizador: si los datos llegan antes, el
/// widget se descarta y la animación termina con él. Nada de red aquí.
///
/// Empieza donde termina el arranque de Android 12+ (la p clara sobre el
/// círculo de tinta del icono): el círculo se recoge, la p toma el color del
/// tema y se corre a su lugar mientras salen «isto»; el punto de la i cae como
/// una moneda y, si hay temporada, la p se viste. Mientras se espera, el punto
/// salta de vez en cuando: es el único indicador de carga.
///
/// Se ve una sola vez por apertura: las pantallas de espera que vienen después
/// (al cambiar de árbol en el arranque, la biometría) siguen donde iba.
class PistoBrandIntro extends StatefulWidget {
  const PistoBrandIntro({
    super.key,
    this.loading = true,
    this.height = 56,
    this.exit,
    this.exitTarget,
  });
  final bool loading;

  /// Alto del logotipo ya armado.
  final double height;

  /// La salida hacia Inicio (0 a 1): el logotipo viaja hasta [exitTarget] (el
  /// logo del encabezado) encogiéndose a su tamaño, y el lema se apaga.
  final Animation<double>? exit;
  final GlobalKey? exitTarget;

  static const entryDuration = Duration(milliseconds: 1100);

  /// Hasta dónde llegó la entrada en esta apertura (0 a 1), compartido por
  /// todas las pantallas de espera: la que viene sigue donde iba la anterior.
  static final progress = ValueNotifier<double>(0);
  static double get _entryDone => progress.value;
  static set _entryDone(double value) => progress.value = value;

  /// Si la entrada llegó a pintarse en esta apertura.
  static bool shown = false;

  /// Para pruebas: que la próxima entrada empiece de cero.
  @visibleForTesting
  static void resetEntry() {
    _entryDone = 0;
    shown = false;
  }

  @override
  State<PistoBrandIntro> createState() => _PistoBrandIntroState();
}

class _PistoBrandIntroState extends State<PistoBrandIntro>
    with TickerProviderStateMixin {
  late final _entry = AnimationController(
    vsync: this,
    duration: PistoBrandIntro.entryDuration,
  );
  late final _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  final _paintKey = GlobalKey();

  /// Del centro del logotipo al centro de la pantalla, donde Android dibujó su
  /// icono de arranque. Se mide después de cada cuadro mientras dura la entrada.
  Offset _toScreenCenter = Offset.zero;

  void _measure() {
    if (!mounted || _entry.value >= 1) return;
    final box = _paintKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    final screen = MediaQuery.sizeOf(context).center(Offset.zero);
    final delta = screen - center;
    if ((delta - _toScreenCenter).distance > .5) {
      setState(() => _toScreenCenter = delta);
    }
  }

  @override
  void initState() {
    super.initState();
    PistoBrandIntro.shown = true;
    _entry.addListener(() {
      if (_entry.value > PistoBrandIntro._entryDone) {
        PistoBrandIntro._entryDone = _entry.value;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _entry
        ..stop()
        ..value = 1;
      _hop
        ..stop()
        ..value = 0;
      return;
    }
    if (!_entry.isAnimating && _entry.value < 1) {
      // Sigue donde iba la pantalla anterior, si la hubo.
      final done = PistoBrandIntro._entryDone;
      if (done >= 1) {
        _entry.value = 1;
      } else {
        _entry.forward(from: done);
      }
    }
    _syncHop();
  }

  @override
  void didUpdateWidget(covariant PistoBrandIntro oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncHop();
  }

  /// Dónde estaba el logotipo y adónde va, medidos al empezar la salida.
  (Rect, Rect)? _flight;

  Matrix4? _exitTransform(double exit) {
    if (exit <= 0) return null;
    if (_flight == null) {
      final from = _paintKey.currentContext?.findRenderObject();
      final to = widget.exitTarget?.currentContext?.findRenderObject();
      if (from is! RenderBox || !from.hasSize) return null;
      final start = from.localToGlobal(Offset.zero) & from.size;
      final end = to is RenderBox && to.hasSize && to.attached
          ? to.localToGlobal(Offset.zero) & to.size
          : start.shift(const Offset(0, -80));
      _flight = (start, end);
    }
    final (start, end) = _flight!;
    final t = const Interval(
      0,
      .78,
      curve: Curves.easeInOutCubic,
    ).transform(exit);
    final scale = 1 + (end.height / start.height - 1) * t;
    final move = (end.center - start.center) * t;
    // Alrededor del centro del dibujo: se mueve y se encoge a la vez.
    final half = start.size.center(Offset.zero);
    return Matrix4.identity()
      ..translateByDouble(move.dx + half.dx, move.dy + half.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-half.dx, -half.dy, 0, 1);
  }

  /// El salto solo mientras se carga, y cuando la entrada ya terminó.
  void _syncHop() {
    if (!widget.loading || reduceMotion(context)) {
      _hop.stop();
      _hop.value = 0;
    } else if (!_hop.isAnimating) {
      _hop.repeat();
    }
  }

  @override
  void dispose() {
    _entry.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final season = theme.extension<PistoBrandSeason>()?.id;
    final layers = brandSeasonLayersFor(season);
    final parts = brandWordmarkParts;
    var frame = parts.p.getBounds().expandToInclude(
      parts.rest.getBounds().expandToInclude(parts.dot.getBounds()),
    );
    for (final (path, _) in layers) {
      frame = frame.expandToInclude(path.getBounds());
    }
    final width = widget.height * frame.width / frame.height;
    return AnimatedBuilder(
      animation: Listenable.merge([_entry, _hop, ?widget.exit]),
      builder: (context, _) {
        if (_entry.value < 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
        }
        final exit = widget.exit?.value ?? 0;
        final tagline =
            const Interval(
              .72,
              1,
              curve: Curves.easeOut,
            ).transform(_entry.value) *
            (1 - const Interval(0, .3).transform(exit));
        final flight = _exitTransform(exit);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: 'Pisto',
              image: true,
              excludeSemantics: true,
              child: Transform(
                transform: flight ?? Matrix4.identity(),
                child: CustomPaint(
                  key: _paintKey,
                  size: Size(width, widget.height),
                  painter: _IntroPainter(
                    entry: _entry.value,
                    hop: _entry.value < 1 || exit > 0
                        ? 0
                        : _hopHeight(_hop.value),
                    ink: colors.onSurface,
                    layers: layers,
                    frame: frame,
                    toScreenCenter: _toScreenCenter,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Opacity(
              opacity: tagline,
              child: Transform.translate(
                offset: Offset(0, 6 * (1 - tagline)),
                child: Text(
                  'Tu dinero, más claro',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Un salto corto al empezar cada vuelta y luego quieto: se lee como «sigue
  /// vivo», no como un spinner nervioso.
  static double _hopHeight(double v) {
    if (v >= .32) return 0;
    return math.sin(v / .32 * math.pi);
  }
}

class _IntroPainter extends CustomPainter {
  _IntroPainter({
    required this.entry,
    required this.hop,
    required this.ink,
    required this.layers,
    required this.frame,
    required this.toScreenCenter,
  });
  final double entry, hop;
  final Color ink;
  final List<(Path, Color)> layers;
  final Rect frame;
  final Offset toScreenCenter;

  /// El icono de arranque de Android 12+: un círculo de 160 dp con la p de
  /// unos 106 dp de alto (el primer plano adaptativo, ampliado a 240 dp).
  static const _splashRadius = 80.0, _splashP = 106.0;

  @override
  void paint(Canvas canvas, Size size) {
    final parts = brandWordmarkParts;
    final pBox = parts.p.getBounds();
    // Fases. Las que mueven usan curvas sin rebote; el rebote es solo del punto.
    final travel = const Interval(
      0,
      .42,
      curve: Curves.easeInOutCubic,
    ).transform(entry);
    final reveal = const Interval(
      .3,
      .72,
      curve: Curves.easeOutCubic,
    ).transform(entry);
    final drop = const Interval(
      .56,
      .92,
      curve: Curves.bounceOut,
    ).transform(entry);
    final dotIn = const Interval(
      .56,
      .64,
      curve: Curves.easeOut,
    ).transform(entry);
    final dress = const Interval(
      .8,
      1,
      curve: Curves.easeOutBack,
    ).transform(entry);
    final dressIn = const Interval(
      .8,
      .92,
      curve: Curves.easeOut,
    ).transform(entry);

    canvas
      ..save()
      ..scale(size.height / frame.height)
      ..translate(-frame.left, -frame.top);

    // La p: del centro (y más grande) a su lugar en la palabra.
    // Unidades del dibujo por punto de pantalla.
    final unitsPerDp = frame.height / size.height;
    final startScale = _splashP * unitsPerDp / pBox.height;
    final start = frame.center + toScreenCenter * unitsPerDp;
    final center = Offset.lerp(start, pBox.center, travel)!;
    final scale = startScale + (1 - startScale) * travel;
    void atP(void Function() draw, {double extra = 1}) {
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..scale(scale * extra)
        ..translate(-pBox.center.dx, -pBox.center.dy);
      draw();
      canvas.restore();
    }

    // «isto» sale desde detrás de la p.
    if (reveal > 0) {
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(
            pBox.right - pBox.width * .2,
            frame.top - frame.height,
            pBox.right + (frame.right - pBox.right) * reveal,
            frame.bottom + frame.height,
          ),
        )
        ..translate(-40 * (1 - reveal), 0)
        ..drawPath(
          parts.rest,
          Paint()..color = ink.withValues(alpha: ink.a * reveal),
        )
        ..restore();
    }

    // El punto de la i cae como una moneda; después, salta mientras se espera.
    if (dotIn > 0) {
      final fall = -180 * (1 - drop) - 34 * hop;
      canvas
        ..save()
        ..translate(0, fall)
        ..drawPath(
          parts.dot,
          Paint()..color = ink.withValues(alpha: ink.a * dotIn),
        )
        ..restore();
    }

    atP(() => canvas.drawPath(parts.p, Paint()..color = ink));

    // El círculo de tinta del icono de arranque se recoge y va descubriendo la
    // p en el color del tema: dentro del círculo sigue clara, sin mezclas grises.
    final close = const Interval(
      0,
      .38,
      curve: Curves.easeInCubic,
    ).transform(entry);
    if (close < 1) {
      final disc = Path()
        ..addOval(
          Rect.fromCircle(
            center: center,
            radius: _splashRadius * unitsPerDp * (1 - close),
          ),
        );
      canvas
        ..save()
        ..clipPath(disc)
        ..drawPath(disc, Paint()..color = PistoTokens.brandInk);
      atP(
        () => canvas.drawPath(parts.p, Paint()..color = PistoTokens.brandLight),
      );
      canvas.restore();
    }

    // La temporada viste la p al final.
    if (dressIn > 0) {
      for (final (path, color) in layers) {
        canvas
          ..save()
          ..translate(pBox.center.dx, pBox.center.dy)
          ..scale(.7 + .3 * dress)
          ..translate(-pBox.center.dx, -pBox.center.dy)
          ..drawPath(path, Paint()..color = color.withValues(alpha: dressIn))
          ..restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IntroPainter old) =>
      old.entry != entry ||
      old.hop != hop ||
      old.ink != ink ||
      !identical(old.layers, layers) ||
      old.frame != frame ||
      old.toScreenCenter != toScreenCenter;
}

enum _Stage { preparing, waking, late, almost }

/// El juego de la espera larga, si no es solo «Junta pisto»: lo arma quien
/// conoce los demás juegos (la app), para que esta pantalla no dependa de
/// ellos.
class WaitingGame {
  const WaitingGame({required this.build, required this.started});

  /// [closing]: el servidor ya contestó y la espera está por terminar.
  final Widget Function(BuildContext context, bool closing) build;

  /// Si ya se empezó a jugar (entonces sigue aunque el servidor conteste).
  final bool Function() started;
}

/// La espera mientras carga la app. Dice en qué va, con lo que se sabe: si el
/// servidor está despertando, cuánto suele tardar (lo midió las veces
/// anteriores) y cuándo ya contestó. En la espera larga, el logotipo sube y
/// abajo se puede jugar «Junta pisto» (ver `junta_pisto.dart`).
class PistoLoadingView extends StatefulWidget {
  const PistoLoadingView({
    super.key,
    this.slow = false,
    this.warmup,
    this.exit,
    this.logoTarget,
    this.game,
  });
  final bool slow;

  /// Lo que se juega en la espera larga; por omisión, «Junta pisto».
  final WaitingGame? game;

  /// La salida hacia Inicio, en la cortina del arranque ([BootCurtain]): el
  /// logotipo sube a su sitio, el mensaje se apaga y las tarjetas suben.
  final Animation<double>? exit;
  final GlobalKey? logoTarget;

  /// Por omisión, el de la app.
  final ServerWarmup? warmup;
  @override
  State<PistoLoadingView> createState() => _PistoLoadingViewState();
}

class _PistoLoadingViewState extends State<PistoLoadingView> {
  final _local = Stopwatch()..start();
  Timer? _tick;
  bool _wasSlow = false;
  late _Stage _stage = _currentStage();

  ServerWarmup get _warmup => widget.warmup ?? ServerWarmup.instance;

  @override
  void initState() {
    super.initState();
    _warmup.addListener(_update);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _update());
  }

  @override
  void didUpdateWidget(covariant PistoLoadingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.warmup != widget.warmup) {
      (oldWidget.warmup ?? ServerWarmup.instance).removeListener(_update);
      _warmup.addListener(_update);
    }
    _update();
  }

  @override
  void dispose() {
    _warmup.removeListener(_update);
    _tick?.cancel();
    super.dispose();
  }

  void _update() {
    final stage = _currentStage();
    if (mounted && stage != _stage) setState(() => _stage = stage);
  }

  /// El tiempo cuenta desde que abrió la app, no desde esta pantalla.
  Duration get _elapsed => _warmup.started ? _warmup.elapsed : _local.elapsed;

  _Stage _currentStage() {
    final elapsed = _elapsed;
    final slow = widget.slow || elapsed >= ServerWarmup.coldStart;
    if (slow) _wasSlow = true;
    if (_warmup.awake) return _wasSlow ? _Stage.almost : _Stage.preparing;
    if (!slow) return _Stage.preparing;
    final estimate = _warmup.estimate;
    final limit = estimate == null
        ? const Duration(seconds: 90)
        : estimate * 1.5 + const Duration(seconds: 10);
    return elapsed > limit ? _Stage.late : _Stage.waking;
  }

  (String, String?) _copy() {
    final estimate = _warmup.estimate;
    return switch (_stage) {
      _Stage.preparing => ('Preparando tu espacio…', null),
      _Stage.waking => (
        'Despertando el servidor…',
        estimate == null
            ? 'La primera conexión puede tardar hasta un minuto y medio. Puedes dejar Pisto abierto.'
            : 'Suele tardar unos ${_seconds(estimate)} segundos. Puedes dejar Pisto abierto.',
      ),
      _Stage.late => (
        'Está tardando más de lo normal…',
        'Seguimos intentando. Si no tienes conexión, revisa tu internet.',
      ),
      _Stage.almost => ('Casi listo…', null),
    };
  }

  /// Redondeado a 5 segundos: es una idea, no una promesa.
  static int _seconds(Duration value) =>
      math.max(5, (value.inMilliseconds / 5000).round() * 5);

  /// El servidor está despertando (o tarda): la espera es larga.
  bool get _waiting => _stage == _Stage.waking || _stage == _Stage.late;

  /// «Junta pisto» solo en la espera larga, con movimiento permitido y espacio
  /// para jugar. Si ya se jugaba y el servidor contestó, sigue hasta que la
  /// pantalla se descarte.
  bool _showGame(BuildContext context, BoxConstraints box) {
    if (reduceMotion(context)) return false;
    if (box.maxHeight < 520) return false;
    if (MediaQuery.textScalerOf(context).scale(16) > 24) return false;
    return _waiting ||
        (_stage == _Stage.almost &&
            (JuntaPistoModel.session.started ||
                (widget.game?.started() ?? false)));
  }

  Widget _status(ThemeData theme, String title, String? detail) =>
      AnimatedSwitcher(
        duration: motionDuration(context, PistoMotion.standard),
        child: Semantics(
          key: ValueKey(_stage),
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: _waiting
                    ? theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      )
                    : theme.textTheme.titleSmall,
              ),
              if (detail != null) ...[
                const SizedBox(height: 8),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  /// Junto al juego: el aviso en una tarjeta, grande y con la mascota que
  /// bosteza (o se preocupa si tarda), para que se lea de un vistazo.
  Widget _waitingCard(
    ThemeData theme,
    String title,
    String? detail, {
    bool compact = false,
  }) {
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final hasMascot = MascotStore.instance.kind != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: PistoTokens.brandInk.withValues(alpha: .08),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          hasMascot ? 8 : 18,
          compact ? 8 : 12,
          18,
          compact ? 10 : 14,
        ),
        child: AnimatedSwitcher(
          duration: motionDuration(context, PistoMotion.standard),
          child: Semantics(
            key: ValueKey(_stage),
            liveRegion: true,
            child: Row(
              children: [
                if (hasMascot)
                  PistoMascot(
                    pose: _stage == _Stage.late
                        ? MascotPose.offline
                        : MascotPose.yawn,
                    size: compact ? 64 : 84,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: PistoLoader(
                      size: 22,
                      color: scheme.onSurface,
                      label: 'Esperando al servidor',
                    ),
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          detail,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, detail) = _copy();
    final status = _status(theme, title, detail);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final game = _showGame(context, box);
            final short = box.maxHeight < 700;
            return AnimatedSwitcher(
              duration: motionDuration(context, PistoMotion.slow),
              switchInCurve: PistoMotion.curve,
              switchOutCurve: PistoMotion.curve,
              child: game
                  ? Column(
                      key: const ValueKey('junta-pisto'),
                      children: [
                        // En pantallas bajas, menos aire: el juego necesita alto.
                        SizedBox(height: short ? 10 : 28),
                        // El punto ya no salta: ahora caen las monedas.
                        PistoBrandIntro(
                          height: short ? 30 : 40,
                          loading: false,
                        ),
                        SizedBox(height: short ? 10 : 20),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: _waitingCard(
                              theme,
                              title,
                              detail,
                              compact: short,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 520),
                              child:
                                  widget.game?.build(context, _warmup.awake) ??
                                  JuntaPistoGame(closing: _warmup.awake),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Stack(
                      key: const ValueKey('calm'),
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                                vertical: 40,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 340,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    PistoBrandIntro(
                                      exit: widget.exit,
                                      exitTarget: widget.logoTarget,
                                    ),
                                    const SizedBox(height: 36),
                                    // Sin el juego, la mascota bosteza mientras
                                    // despierta el servidor.
                                    if (_waiting) ...[
                                      PistoMascot(
                                        pose: _stage == _Stage.late
                                            ? MascotPose.offline
                                            : MascotPose.yawn,
                                        size: 104,
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    widget.exit == null
                                        ? status
                                        : FadeTransition(
                                            opacity: ReverseAnimation(
                                              CurvedAnimation(
                                                parent: widget.exit!,
                                                curve: const Interval(0, .25),
                                              ),
                                            ),
                                            child: status,
                                          ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Las tarjetas de la billetera asoman desde abajo: lo
                        // que viene es Inicio. Solo si sobra alto para no
                        // tapar el mensaje.
                        if (box.maxHeight >= 560 &&
                            MediaQuery.textScalerOf(context).scale(16) <= 24)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: -MediaQuery.paddingOf(context).bottom,
                            child: Center(
                              child: PeekingCards(exit: widget.exit),
                            ),
                          ),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}

/// Cuatro tarjetas apiladas que suben una tras otra y se quedan asomando por
/// el borde de abajo, como la billetera que espera en Inicio. Solo adorno: el
/// lector de pantalla no las anuncia. Con «reducir animaciones» ya están ahí.
class PeekingCards extends StatefulWidget {
  const PeekingCards({super.key, this.exit});

  /// Al salir hacia Inicio suben hacia donde estará la billetera y se apagan.
  final Animation<double>? exit;

  /// Hasta dónde subieron en esta apertura: al cambiar de pantalla de espera
  /// siguen donde iban en lugar de volver a empezar.
  static double _done = 0;

  @visibleForTesting
  static void reset() => _done = 0;

  static const _colors = [
    (Color(0xFF3B3A40), Color(0xFF1F1E22)),
    (Color(0xFF3C9A66), Color(0xFF24764A)),
    (Color(0xFF8A62E0), Color(0xFF6440BE)),
    (Color(0xFF2F56B8), Color(0xFF1E3F95)),
  ];

  @override
  State<PeekingCards> createState() => _PeekingCardsState();
}

class _PeekingCardsState extends State<PeekingCards>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rise = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..addListener(() => PeekingCards._done = _rise.value);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _rise.value = 1;
    } else if (_rise.value == 0 && !_rise.isAnimating) {
      _rise.forward(from: PeekingCards._done);
    }
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const width = 210.0, height = 132.0, step = 20.0;
    const count = 4;
    final exit = widget.exit;
    final stack = SizedBox(
      width: width,
      height: step * (count - 1) + 46,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedBuilder(
              animation: _rise,
              builder: (context, child) {
                // Empiezan cuando la p ya se abrió en el logotipo.
                final start = .28 + i * .09;
                final local = ((_rise.value - start) / .45).clamp(0.0, 1.0);
                final eased = PistoMotion.spring.transform(local);
                return Positioned(
                  left: 0,
                  right: 0,
                  top: i * step + (1 - eased) * 180,
                  height: height,
                  child: Opacity(opacity: local == 0 ? 0 : 1, child: child),
                );
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      PeekingCards._colors[i].$1,
                      PeekingCards._colors[i].$2,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .12),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    return ExcludeSemantics(
      child: exit == null
          ? stack
          : AnimatedBuilder(
              animation: exit,
              builder: (context, child) {
                final up = const Interval(
                  0,
                  .8,
                  curve: Curves.easeInCubic,
                ).transform(exit.value);
                return Transform.translate(
                  offset: Offset(0, -up * 260),
                  child: Opacity(
                    opacity: 1 - const Interval(.2, .7).transform(exit.value),
                    child: child,
                  ),
                );
              },
              child: stack,
            ),
    );
  }
}
