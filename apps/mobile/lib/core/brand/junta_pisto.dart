import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../money_format.dart';
import '../motion/haptics.dart';
import '../motion/motion.dart';
import '../theme/semantic_colors.dart';
import 'pisto_logo.dart';

/// «Junta pisto»: el minijuego de la espera larga, cuando el servidor gratuito
/// está despertando. Caen monedas como el punto de la i del logotipo, billetes
/// y alguna factura; la persona mueve la alcancía con el dedo. Es opcional: si
/// nadie juega, solo caen cosas mientras el aviso de arriba sigue diciendo en
/// qué va la carga.
///
/// El juego no espera a nadie: cuando llegan los datos la pantalla se descarta
/// y lo juntado se anuncia en la app (ver [JuntaPistoModel.takeResult]).

/// Lo que cae.
enum JuntaItemKind { coin, bill, receipt }

class JuntaItem {
  JuntaItem(this.kind, {required this.x, required this.speed, this.y = -32});
  final JuntaItemKind kind;

  /// Posición horizontal como fracción del ancho del campo (0 a 1), para que un
  /// giro de pantalla no mueva lo que ya cae.
  final double x;

  /// Puntos desde el borde superior del campo.
  double y;

  /// Puntos por segundo.
  final double speed;

  /// Vuelta de la moneda o vaivén del papel, en radianes.
  double spin = 0;

  /// Lo que vale al caer en la alcancía, en unidades menores.
  int get value => switch (kind) {
    JuntaItemKind.coin => JuntaPistoModel.coinValue,
    JuntaItemKind.bill => JuntaPistoModel.billValue,
    JuntaItemKind.receipt => JuntaPistoModel.receiptValue,
  };
}

/// Un «+L 1.00» que sube y se desvanece donde se atrapó algo.
class JuntaPop {
  JuntaPop({required this.x, required this.y, this.amount, this.label});
  final double x, y;
  final int? amount;
  final String? label;
  double age = 0;
  static const life = .9;
}

/// De qué es una chispa: lo atrapado le da su color.
enum JuntaSparkKind { coin, bill, receipt, streak }

/// Una chispa que salta de la boca de la alcancía al atrapar algo. Solo dibujo.
class JuntaSpark {
  JuntaSpark({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.kind,
  });
  double x, y, vx, vy;
  final JuntaSparkKind kind;
  double age = 0;
  static const life = .6;
}

/// Lo que se juntó en una espera, para anunciarlo al entrar.
typedef JuntaResult = ({int score, int? previousRecord, String currency});

/// Las reglas y el estado del juego, sin dibujo: se prueban sin pantalla.
///
/// Hay una partida por apertura de la app ([session]), compartida por todas
/// las pantallas de espera: si el árbol cambia a media espera (biometría,
/// espacio), el juego sigue donde iba.
class JuntaPistoModel {
  JuntaPistoModel({math.Random? random}) : _random = random ?? math.Random();
  final math.Random _random;

  static JuntaPistoModel session = JuntaPistoModel();

  /// Para pruebas: una partida nueva (opcionalmente con azar fijo).
  @visibleForTesting
  static void resetSession([JuntaPistoModel? model]) =>
      session = model ?? JuntaPistoModel();

  static const coinValue = 100, billValue = 500, receiptValue = -300;

  /// Atrapadas seguidas sin factura para que todo valga doble.
  static const streakForDouble = 8;

  static const basketWidth = 84.0, basketHeight = 72.0, basketBottom = 6.0;

  final items = <JuntaItem>[];
  final pops = <JuntaPop>[];
  final sparks = <JuntaSpark>[];

  /// Lo que se ve dentro del frasco, del fondo hacia arriba (monedas y
  /// billetes). Una factura se lleva lo de encima.
  final stash = <JuntaItemKind>[];
  static const stashMax = 24;

  /// Sacudida del frasco al atrapar una factura (1 recién atrapada, baja a 0).
  double shake = 0;

  /// Azar solo para el dibujo: no cambia lo que cae.
  final _sparkRandom = math.Random();

  /// En unidades menores; nunca baja de cero.
  int score = 0;
  int caught = 0;
  int streak = 0;

  /// Segundos jugados.
  double time = 0;

  /// Centro de la alcancía como fracción del ancho.
  double basket = .5;
  double _target = .5;

  /// La persona ya movió la alcancía al menos una vez.
  bool steered = false;

  /// Ya hubo una pantalla de juego en esta partida.
  bool started = false;

  /// El servidor contestó: no cae nada nuevo; lo que ya cae termina de caer.
  bool closing = false;

  /// Rebote de la alcancía al atrapar (1 recién atrapado, baja a 0).
  double pulse = 0;

  /// Ya salió la primera factura (para explicar que restan).
  bool sawReceipt = false;

  double _untilSpawn = .5;

  bool get doubled => streak >= streakForDouble;

  void steer(double fraction) {
    _target = fraction.clamp(0.0, 1.0);
    steered = true;
  }

  /// Centro de la alcancía en puntos dentro de un campo de [width].
  double basketCenter(double width) => (basket * width).clamp(
    math.min(basketWidth / 2, width / 2),
    math.max(width - basketWidth / 2, width / 2),
  );

  /// Altura de la boca de la alcancía en un campo de [height].
  static double mouthY(double height) =>
      height - basketBottom - basketHeight + 8;

  /// Avanza [dt] segundos en un campo de [size]. Devuelve lo atrapado en este
  /// paso (para la háptica).
  List<JuntaItem> step(double dt, Size size) {
    if (size.isEmpty || dt <= 0) return const [];
    time += dt;
    basket += (_target - basket) * (1 - math.exp(-dt * 18));
    pulse = math.max(0, pulse - dt * 3.5);
    shake = math.max(0, shake - dt * 2.4);

    if (!closing) {
      _untilSpawn -= dt;
      if (_untilSpawn <= 0) {
        _spawn(size.width);
        final level = (time / 75).clamp(0.0, 1.0);
        _untilSpawn = _lerp(.7, .34, level) * (.75 + _random.nextDouble() * .5);
      }
    }

    final mouth = mouthY(size.height);
    final center = basketCenter(size.width);
    final caughtNow = <JuntaItem>[];
    for (final item in [...items]) {
      final before = item.y;
      item.y += item.speed * dt;
      item.spin += dt * (item.kind == JuntaItemKind.coin ? 5 : 2.2);
      if (before < mouth && item.y >= mouth) {
        final reach = basketWidth / 2 - 6 + _radius(item.kind) * .5;
        if ((item.x * size.width - center).abs() <= reach) {
          items.remove(item);
          caughtNow.add(item);
          _collect(item, center, mouth);
          continue;
        }
      }
      if (item.y > size.height + 48) items.remove(item);
    }

    for (final pop in [...pops]) {
      pop.age += dt;
      if (pop.age >= JuntaPop.life) pops.remove(pop);
    }
    for (final spark in [...sparks]) {
      spark.age += dt;
      spark
        ..vy += 900 * dt
        ..x += spark.vx * dt
        ..y += spark.vy * dt;
      if (spark.age >= JuntaSpark.life) sparks.remove(spark);
    }
    return caughtNow;
  }

  void _spawn(double width) {
    final level = (time / 75).clamp(0.0, 1.0);
    final roll = _random.nextDouble();
    // Los primeros segundos, solo monedas: primero se aprende a atrapar.
    final kind = time < 6
        ? JuntaItemKind.coin
        : roll < .2
        ? JuntaItemKind.receipt
        : roll < .3
        ? JuntaItemKind.bill
        : JuntaItemKind.coin;
    if (kind == JuntaItemKind.receipt) sawReceipt = true;
    final margin = width <= 0 ? .1 : math.min(.4, 26 / width);
    var speed = _lerp(165, 320, level) * (.85 + _random.nextDouble() * .3);
    if (kind == JuntaItemKind.receipt) speed *= 1.1;
    if (kind == JuntaItemKind.bill) speed *= .9;
    items.add(
      JuntaItem(
        kind,
        x: margin + _random.nextDouble() * (1 - 2 * margin),
        speed: speed,
      )..spin = _random.nextDouble() * math.pi,
    );
  }

  void _collect(JuntaItem item, double center, double mouth) {
    final x = center;
    if (item.kind == JuntaItemKind.receipt) {
      streak = 0;
      score = math.max(0, score + item.value);
      pops.add(JuntaPop(x: x, y: mouth, amount: item.value));
      pulse = .6;
      shake = 1;
      // La factura se lleva lo de encima del frasco.
      for (var i = 0; i < 2 && stash.isNotEmpty; i++) {
        stash.removeLast();
      }
      _burst(x, mouth, JuntaSparkKind.receipt, 7);
      return;
    }
    final value = item.value * (doubled ? 2 : 1);
    score += value;
    caught++;
    streak++;
    pulse = 1;
    if (stash.length < stashMax) stash.add(item.kind);
    pops.add(JuntaPop(x: x, y: mouth, amount: value));
    _burst(
      x,
      mouth,
      item.kind == JuntaItemKind.bill
          ? JuntaSparkKind.bill
          : JuntaSparkKind.coin,
      item.kind == JuntaItemKind.bill ? 10 : 6,
    );
    if (streak == streakForDouble) {
      pops.add(JuntaPop(x: x, y: mouth - 26, label: 'Racha ×2'));
      _burst(x, mouth, JuntaSparkKind.streak, 16, force: 1.5);
    }
  }

  /// Chispas desde la boca del frasco, hacia arriba y abiertas.
  void _burst(
    double x,
    double y,
    JuntaSparkKind kind,
    int count, {
    double force = 1,
  }) {
    for (var i = 0; i < count; i++) {
      final angle = -math.pi / 2 + (_sparkRandom.nextDouble() - .5) * 2.2;
      final speed = (160 + _sparkRandom.nextDouble() * 180) * force;
      sparks.add(
        JuntaSpark(
          x: x + (_sparkRandom.nextDouble() - .5) * 30,
          y: y,
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed,
          kind: kind,
        ),
      );
    }
  }

  static double _radius(JuntaItemKind kind) => switch (kind) {
    JuntaItemKind.coin => 13,
    JuntaItemKind.bill => 22,
    JuntaItemKind.receipt => 14,
  };

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  // ── Récord y moneda, guardados en el teléfono ────────────────────────────

  static const _recordKey = 'pisto.juntaPisto.record';
  static const _currencyKey = 'pisto.juntaPisto.currency';

  /// Para pruebas.
  @visibleForTesting
  static Future<SharedPreferences> Function() prefs =
      SharedPreferences.getInstance;

  static int? _record;
  static String _currency = 'HNL';
  static String? _savedCurrency;
  static bool _loaded = false;

  static int? get record => _record;
  static String get currency => _currency;

  /// Lee el récord y la moneda del último espacio. Una vez por apertura.
  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final store = await prefs();
      _record = store.getInt(_recordKey);
      // Si el espacio ya dijo su moneda en esta apertura, esa gana.
      if (_savedCurrency == null) {
        _currency = store.getString(_currencyKey) ?? _currency;
      }
    } catch (_) {
      /* Sin récord: el juego sigue igual. */
    }
  }

  /// La moneda del espacio abierto: la próxima espera cuenta en ella.
  static Future<void> rememberCurrency(String code) async {
    if (code == _savedCurrency) return;
    _currency = _savedCurrency = code;
    try {
      await (await prefs()).setString(_currencyKey, code);
    } catch (_) {
      /* Se queda la de siempre. */
    }
  }

  @visibleForTesting
  static void resetStored() {
    _record = null;
    _currency = 'HNL';
    _savedCurrency = null;
    _loaded = false;
  }

  /// Lo juntado en esta espera, una sola vez, y empieza una partida nueva para
  /// la próxima. Null si no se atrapó nada (nadie jugó).
  static JuntaResult? takeResult() {
    final played = session;
    if (!played.started) return null;
    session = JuntaPistoModel();
    if (played.caught == 0 || played.score <= 0) return null;
    final previous = saveScore(played.score);
    return (score: played.score, previousRecord: previous, currency: _currency);
  }

  /// Guarda [score] si supera el récord. Devuelve el récord de antes (null si
  /// no había). Lo usan la espera y las rondas de «Más».
  static int? saveScore(int score) {
    final previous = _record;
    if (score > 0 && (previous == null || score > previous)) {
      _record = score;
      prefs()
          .then((store) => store.setInt(_recordKey, score))
          .catchError((_) => false);
    }
    return previous;
  }

  /// El aviso al entrar a la app.
  static String describe(JuntaResult result) {
    final amount = formatAmount(BigInt.from(result.score), result.currency);
    final previous = result.previousRecord;
    if (previous == null) {
      return 'Juntaste $amount mientras Pisto despertaba.';
    }
    if (result.score > previous) {
      return '¡Nuevo récord! Juntaste $amount mientras Pisto despertaba.';
    }
    final best = formatAmount(BigInt.from(previous), result.currency);
    return 'Juntaste $amount mientras Pisto despertaba. Tu récord: $best.';
  }
}

/// El campo de juego con el marcador. Lo pone [PistoLoadingView] solo en las
/// esperas largas y nunca con «reducir animaciones»; también la pantalla
/// «Junta pisto» de «Más», en rondas con tiempo ([round]).
class JuntaPistoGame extends StatefulWidget {
  const JuntaPistoGame({
    super.key,
    this.closing = false,
    this.model,
    this.round,
    this.onFinished,
  });

  /// El servidor ya contestó: deja de caer lo nuevo.
  final bool closing;

  /// Por omisión, la partida de esta apertura.
  final JuntaPistoModel? model;

  /// Una ronda con tiempo: al acabarse deja de caer lo nuevo y, cuando cae lo
  /// último, llama a [onFinished] con lo juntado. Sin ella, dura lo que la espera.
  final Duration? round;
  final ValueChanged<int>? onFinished;

  @override
  State<JuntaPistoGame> createState() => _JuntaPistoGameState();
}

class _JuntaPistoGameState extends State<JuntaPistoGame>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  Duration _last = Duration.zero;
  Size _size = Size.zero;
  bool _finished = false;

  double? get _roundSeconds =>
      widget.round == null ? null : widget.round!.inMilliseconds / 1000;

  /// Segundos que le quedan a la ronda, redondeados hacia arriba.
  int get _left => math.max(0, (_roundSeconds! - _model.time).ceil());

  JuntaPistoModel get _model => widget.model ?? JuntaPistoModel.session;

  @override
  void initState() {
    super.initState();
    _model.started = true;
    if (widget.round == null) _model.closing = widget.closing;
    JuntaPistoModel.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant JuntaPistoGame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.round == null) _model.closing = widget.closing;
  }

  void _tick(Duration elapsed) {
    // Tope por cuadro: al volver de segundo plano no hay un salto enorme.
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    _last = elapsed;
    final model = _model;
    final score = model.score, streak = model.streak, closing = model.closing;
    final hadReceipt = model.sawReceipt;
    final left = _roundSeconds == null ? 0 : _left;
    final round = _roundSeconds;
    if (round != null && model.time >= round) model.closing = true;
    final caught = model.step(dt, _size);
    if (round != null &&
        model.closing &&
        model.items.isEmpty &&
        model.pops.isEmpty &&
        model.sparks.isEmpty &&
        !_finished) {
      _finished = true;
      _ticker.stop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFinished?.call(model.score);
      });
    }
    for (final item in caught) {
      if (item.kind == JuntaItemKind.receipt) {
        Haptics.snap();
      } else {
        Haptics.selection();
      }
    }
    if (score != model.score ||
        streak != model.streak ||
        closing != model.closing ||
        hadReceipt != model.sawReceipt ||
        (round != null && left != _left)) {
      setState(() {});
    }
    _frame.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  String _hint() {
    final model = _model;
    final timed = widget.round != null;
    if (model.closing) {
      return timed ? '¡Tiempo!' : '¡Pisto despertó! Ya entramos…';
    }
    final tip = !model.steered
        ? 'Desliza para mover la alcancía'
        : model.doubled
        ? 'Esquiva las facturas o pierdes la racha'
        : model.sawReceipt
        ? 'Esquiva las facturas, que restan'
        : 'Junta $_streakGoal seguidas y valen doble';
    return timed ? 'Quedan $_left s · $tip' : tip;
  }

  static const _streakGoal = JuntaPistoModel.streakForDouble;

  void _steer(Offset position) {
    if (_size.width <= 0) return;
    _model.steer(position.dx / _size.width);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final model = _model;
    final currency = JuntaPistoModel.currency;
    final record = JuntaPistoModel.record;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final figures = const [FontFeature.tabularFigures()];
    // Sin alto para el marcador y la cancha (por ejemplo, mientras la pantalla
    // cambia a letra grande) no se dibuja: mejor nada que algo cortado.
    return LayoutBuilder(
      builder: (context, box) => box.maxHeight < 220
          ? const SizedBox.shrink()
          : _layout(context, model, currency, record, muted, figures),
    );
  }

  Widget _layout(
    BuildContext context,
    JuntaPistoModel model,
    String currency,
    int? record,
    TextStyle? muted,
    List<FontFeature> figures,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      container: true,
      label: widget.round != null
          ? 'Mueve la alcancía para juntar monedas.'
          : 'Juego opcional mientras Pisto despierta. Mueve la alcancía '
                'para juntar monedas.',
      child: Column(
        children: [
          // El marcador en una tarjeta blanca, como el de los otros juegos.
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? colors.surfaceContainerHigh
                  : colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('En tu alcancía', style: muted),
                      // Un salto corto cada vez que sube.
                      TweenAnimationBuilder<double>(
                        key: ValueKey(model.score),
                        tween: Tween(begin: model.score > 0 ? 1.14 : 1, end: 1),
                        duration: motionDuration(context, PistoMotion.slow),
                        curve: PistoMotion.spring,
                        builder: (context, scale, child) => Transform.scale(
                          scale: scale,
                          alignment: Alignment.centerLeft,
                          child: child,
                        ),
                        child: Text(
                          formatAmount(BigInt.from(model.score), currency),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: figures,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _StreakMeter(
                        streak: model.streak,
                        doubled: model.doubled,
                      ),
                    ],
                  ),
                ),
                if (record != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Récord', style: muted),
                      Text(
                        formatAmount(
                          BigInt.from(math.max(record, model.score)),
                          currency,
                        ),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: figures,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const SizedBox(height: 18),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(_hint(), textAlign: TextAlign.center, style: muted),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                _size = box.biggest;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (details) => _steer(details.localPosition),
                  onPanUpdate: (details) => _steer(details.localPosition),
                  child: ClipRect(
                    child: CustomPaint(
                      size: box.biggest,
                      painter: _JuntaPainter.of(
                        context,
                        model: model,
                        repaint: _frame,
                        round: _roundSeconds,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Ocho puntos bajo el marcador: cuánto falta para la racha ×2. Con la racha,
/// una ficha verde «Racha ×2».
class _StreakMeter extends StatelessWidget {
  const _StreakMeter({required this.streak, required this.doubled});
  final int streak;
  final bool doubled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final income = PistoColors.of(context).income;
    final ink = theme.colorScheme.onSurface;
    const goal = JuntaPistoModel.streakForDouble;
    return Semantics(
      label: doubled
          ? 'Racha por dos activa'
          : 'Racha: $streak de $goal para valer doble',
      excludeSemantics: true,
      child: SizedBox(
        height: 18,
        child: AnimatedSwitcher(
          duration: motionDuration(context, PistoMotion.standard),
          child: doubled
              ? DecoratedBox(
                  key: const ValueKey('x2'),
                  decoration: BoxDecoration(
                    color: income,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'Racha ×2',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.scaffoldBackgroundColor,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                  ),
                )
              : Row(
                  key: const ValueKey('dots'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < goal; i++)
                      AnimatedContainer(
                        duration: motionDuration(context, PistoMotion.fast),
                        margin: const EdgeInsets.only(right: 4),
                        width: i < streak ? 8 : 6,
                        height: i < streak ? 8 : 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < streak
                              ? income
                              : ink.withValues(alpha: .16),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Lo que cae en el juego, quieto y dibujado igual: para las reglas y la portada.
/// Así, en Navidad las reglas enseñan la esfera que de verdad cae.
class JuntaItemMark extends StatelessWidget {
  const JuntaItemMark(this.kind, {super.key, this.scale = 1});
  final JuntaItemKind kind;
  final double scale;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size:
        switch (kind) {
          JuntaItemKind.coin => const Size(28, 32),
          JuntaItemKind.bill => const Size(44, 24),
          JuntaItemKind.receipt => const Size(28, 36),
        } *
        scale,
    painter: _MarkPainter(
      kind,
      scale,
      _JuntaPainter.of(
        context,
        model: JuntaPistoModel(),
        repaint: const AlwaysStoppedAnimation(0),
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.kind, this.scale, this.game);
  final JuntaItemKind kind;
  final double scale;
  final _JuntaPainter game;

  @override
  void paint(Canvas canvas, Size size) {
    // La esfera lleva su gancho arriba: baja un poco para quedar centrada.
    final hook = kind == JuntaItemKind.coin && game.season == 'navidad';
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale);
    game._item(canvas, kind, Offset(0, hook ? 2.5 : 0), 0);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => true;
}

class _JuntaPainter extends CustomPainter {
  /// Con los colores, la letra y la temporada de [context].
  factory _JuntaPainter.of(
    BuildContext context, {
    required JuntaPistoModel model,
    required Listenable repaint,
    double? round,
  }) {
    final theme = Theme.of(context);
    return _JuntaPainter(
      model: model,
      repaint: repaint,
      ink: theme.colorScheme.onSurface,
      paper: theme.scaffoldBackgroundColor,
      surface: theme.colorScheme.surface,
      pistoColors: PistoColors.of(context),
      muted: theme.colorScheme.onSurfaceVariant,
      season: theme.extension<PistoBrandSeason>()?.id,
      currency: JuntaPistoModel.currency,
      textStyle: theme.textTheme.titleSmall ?? const TextStyle(),
      round: round,
    );
  }

  _JuntaPainter({
    required this.model,
    required Listenable repaint,
    required this.ink,
    required this.paper,
    required this.surface,
    required this.pistoColors,
    required this.muted,
    required this.season,
    required this.currency,
    required this.textStyle,
    this.round,
  }) : super(repaint: repaint);

  final JuntaPistoModel model;
  final Color ink, paper, surface, muted;
  final PistoColors pistoColors;
  final String? season;
  final String currency;
  final TextStyle textStyle;

  /// Segundos de la ronda (solo en «Más»): dibuja la barra de tiempo.
  final double? round;

  /// El «5» del billete, armado una vez por pintor.
  late final TextPainter _five = TextPainter(
    text: TextSpan(
      text: '5',
      style: TextStyle(
        fontFamily: textStyle.fontFamily,
        fontSize: 9,
        fontWeight: FontWeight.w800,
        height: 1,
        color: pistoColors.income,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  /// Brillo del vidrio y de las monedas: claro en los dos modos.
  Color get _glint => Color.lerp(paper, Colors.white, .7)!;

  /// El canto de las monedas: la tinta, un poco hacia el papel.
  Color get _edge => Color.lerp(ink, paper, .45)!;

  @override
  void paint(Canvas canvas, Size size) {
    _ground(canvas, size);
    if (round != null) _timer(canvas, size);
    for (final item in model.items) {
      final center = Offset(item.x * size.width, item.y);
      _trail(canvas, center, item);
      _item(canvas, item.kind, center, item.spin);
    }
    _basket(canvas, size);
    for (final spark in model.sparks) {
      _spark(canvas, spark);
    }
    for (final pop in model.pops) {
      _pop(canvas, pop);
    }
  }

  /// Una moneda (en Navidad, una esfera), un billete o una factura.
  void _item(Canvas canvas, JuntaItemKind kind, Offset center, double spin) {
    switch (kind) {
      case JuntaItemKind.coin:
        season == 'navidad'
            ? _ornament(canvas, center, spin)
            : _coin(canvas, center, spin);
      case JuntaItemKind.bill:
        _bill(canvas, center, spin);
      case JuntaItemKind.receipt:
        _receipt(canvas, center, spin);
    }
  }

  /// La línea del suelo donde se apoya el frasco.
  void _ground(Canvas canvas, Size size) {
    final y = size.height - JuntaPistoModel.basketBottom + 1;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = pistoColors.line
        ..strokeWidth = 1,
    );
  }

  /// La barra del tiempo de la ronda, arriba: se acorta y, en los últimos diez
  /// segundos, se pone roja.
  void _timer(Canvas canvas, Size size) {
    final total = round!;
    final left = (1 - model.time / total).clamp(0.0, 1.0);
    final hurry = total - model.time <= 10;
    const inset = 24.0, y = 6.0;
    final track = Paint()
      ..color = ink.withValues(alpha: .1)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      const Offset(inset, y),
      Offset(size.width - inset, y),
      track,
    );
    if (left <= 0) return;
    canvas.drawLine(
      const Offset(inset, y),
      Offset(inset + (size.width - 2 * inset) * left, y),
      track..color = hurry ? pistoColors.negative : ink,
    );
  }

  /// Una estela corta sobre lo que cae, más larga cuanto más rápido.
  void _trail(Canvas canvas, Offset center, JuntaItem item) {
    final length = item.speed * .07;
    final top = center.translate(0, -length - 10);
    canvas.drawLine(
      top,
      center.translate(0, -10),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink.withValues(alpha: 0), ink.withValues(alpha: .1)],
        ).createShader(Rect.fromPoints(top, center))
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round,
    );
  }

  /// La moneda es el punto de la i: tinta, con un aro claro. Al girar se ve su
  /// canto y un brillo; en racha ×2 el aro es verde (vale doble).
  void _coin(Canvas canvas, Offset center, double spin) {
    const r = 13.0;
    final turn = math.max(.16, math.cos(spin).abs());
    final side = math.sin(spin).sign;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      // El canto: la misma moneda, corrida hacia el lado al que gira.
      ..drawOval(
        Rect.fromCenter(
          center: Offset(side * (1 - turn) * 3.2, 0),
          width: 2 * r * turn + 1.5,
          height: 2 * r,
        ),
        Paint()..color = _edge,
      )
      ..drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 2 * r * turn,
          height: 2 * r,
        ),
        Paint()..color = ink,
      )
      ..drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: (2 * r - 9) * turn,
          height: 2 * r - 9,
        ),
        Paint()
          ..color = model.doubled
              ? pistoColors.income
              : paper.withValues(alpha: .55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = model.doubled ? 2.2 : 1.6,
      );
    if (turn > .55) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset.zero,
          width: (2 * r - 4) * turn,
          height: 2 * r - 4,
        ),
        math.pi * 1.08,
        math.pi * .32,
        false,
        Paint()
          ..color = _glint.withValues(alpha: .55)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.8,
      );
    }
    canvas.restore();
  }

  /// En Navidad la moneda es una esfera del árbol, con el rojo del lazo.
  void _ornament(Canvas canvas, Offset center, double spin) {
    const r = 13.0;
    final sway = math.sin(spin) * .18;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(sway)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(0, -r - 2), width: 9, height: 6),
          const Radius.circular(2),
        ),
        Paint()..color = ink,
      )
      ..drawCircle(Offset.zero, r, Paint()..color = const Color(0xFFD94B46));
    if (model.doubled) {
      canvas.drawCircle(
        Offset.zero,
        r + 2.5,
        Paint()
          ..color = pistoColors.income
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    canvas
      ..drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r - 4),
        math.pi * 1.1,
        math.pi * .45,
        false,
        Paint()
          ..color = Colors.white.withValues(alpha: .7)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.2,
      )
      ..restore();
  }

  /// El billete, en el verde de los ingresos, con su valor en el centro. Se
  /// dobla un poco al caer, como papel.
  void _bill(Canvas canvas, Offset center, double spin) {
    final tilt = math.sin(spin) * .35;
    final flex = .82 + .18 * math.cos(spin * 1.6).abs();
    final rect = Rect.fromCenter(center: Offset.zero, width: 44, height: 24);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(tilt)
      ..scale(1, flex)
      ..drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = pistoColors.income,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(rect.deflate(3), const Radius.circular(2)),
        Paint()
          ..color = paper.withValues(alpha: .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      )
      ..drawCircle(
        Offset.zero,
        6.5,
        Paint()..color = paper.withValues(alpha: .9),
      );
    _five.paint(canvas, Offset(-_five.width / 2, -_five.height / 2));
    canvas.restore();
  }

  /// La factura: papel con renglones, borde dentado y el total en rojo.
  void _receipt(Canvas canvas, Offset center, double spin) {
    const w = 26.0, h = 34.0;
    final sway = math.sin(spin) * .22;
    final shape = Path()
      ..moveTo(-w / 2, -h / 2)
      ..lineTo(w / 2, -h / 2)
      ..lineTo(w / 2, h / 2);
    const teeth = 4;
    for (var i = 0; i < teeth; i++) {
      final right = w / 2 - i * w / teeth;
      shape
        ..lineTo(right - w / teeth / 2, h / 2 - 4)
        ..lineTo(right - w / teeth, h / 2);
    }
    shape.close();
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(sway)
      ..drawPath(shape, Paint()..color = surface)
      ..drawPath(
        shape,
        Paint()
          ..color = pistoColors.lineStrong
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeJoin = StrokeJoin.round,
      );
    final line = Paint()
      ..color = muted.withValues(alpha: .7)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final (y, end) in [(-10.0, 6.0), (-5.0, 2.0), (0.0, 5.0)]) {
      canvas.drawLine(Offset(-7, y), Offset(end, y), line);
    }
    canvas
      ..drawLine(
        const Offset(-7, 7),
        const Offset(7, 7),
        Paint()
          ..color = pistoColors.negative
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  /// La alcancía: un frasco de vidrio sobre el suelo, con lo atrapado apilado
  /// dentro y una etiqueta con la p de la marca. Rebota al atrapar, se sacude
  /// con una factura y, en racha ×2, brilla en verde.
  void _basket(Canvas canvas, Size size) {
    const w = JuntaPistoModel.basketWidth, h = JuntaPistoModel.basketHeight;
    final shakeX = math.sin(model.time * 46) * 7 * model.shake;
    final cx = model.basketCenter(size.width) + shakeX;
    final bottom = size.height - JuntaPistoModel.basketBottom;
    final squash = 1 - .08 * math.sin(model.pulse * math.pi);

    // Sombra en el suelo y, con la racha, un brillo verde detrás.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, bottom + 1),
        width: (w - 10) * (1 + (1 - squash)),
        height: 7,
      ),
      Paint()
        ..color = ink.withValues(alpha: .12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    if (model.doubled) {
      final beat = .55 + .45 * math.sin(model.time * 6).abs();
      canvas.drawCircle(
        Offset(cx, bottom - h / 2),
        h * .78,
        Paint()
          ..color = pistoColors.income.withValues(alpha: .22 * beat)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }

    canvas
      ..save()
      ..translate(cx, bottom)
      ..scale(1 + (1 - squash) * .6, squash)
      ..translate(0, -h);

    final body = RRect.fromRectAndCorners(
      const Rect.fromLTWH(-w / 2 + 4, 12, w - 8, h - 12),
      topLeft: const Radius.circular(12),
      topRight: const Radius.circular(12),
      bottomLeft: const Radius.circular(20),
      bottomRight: const Radius.circular(20),
    );

    // El vidrio, apenas teñido, y lo atrapado apilado dentro.
    canvas
      ..save()
      ..clipRRect(body)
      ..drawRRect(body, Paint()..color = ink.withValues(alpha: .04));
    _stash(canvas, body);
    canvas.restore();

    // Reflejo del vidrio.
    canvas.drawLine(
      Offset(body.left + 8, body.top + 10),
      Offset(body.left + 8, body.bottom - 16),
      Paint()
        ..color = _glint.withValues(alpha: .5)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas
      ..drawRRect(body, stroke)
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-w / 2 + 12, 4, w - 24, 9),
          const Radius.circular(4),
        ),
        Paint()..color = ink,
      );

    // La etiqueta del frasco con la p de la marca.
    final label = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, 36), width: 34, height: 24),
      const Radius.circular(5),
    );
    canvas
      ..drawRRect(label, Paint()..color = paper)
      ..drawRRect(
        label,
        Paint()
          ..color = ink.withValues(alpha: .7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    final p = brandWordmarkParts.p;
    final pBox = p.getBounds();
    final scale = 15 / pBox.height;
    canvas
      ..save()
      ..translate(0, 36)
      ..scale(scale)
      ..translate(-pBox.center.dx, -pBox.center.dy)
      ..drawPath(p, Paint()..color = ink)
      ..restore()
      ..restore();
  }

  /// Lo atrapado, apilado desde el fondo del frasco: monedas acostadas (óvalos
  /// de tinta con su canto) y billetes verdes, en filas de tres algo corridas.
  void _stash(Canvas canvas, RRect body) {
    final stash = model.stash;
    const perRow = 3, rowHeight = 5.6, spacing = 19.0;
    for (var i = 0; i < stash.length; i++) {
      final row = i ~/ perRow, col = i % perRow;
      // Corrimiento fijo por posición: la pila no baila entre cuadros.
      final jitter = ((i * 37) % 7 - 3).toDouble();
      final x = (col - 1) * spacing + (row.isOdd ? 6 : -3) + jitter * .6;
      final y = body.bottom - 7 - row * rowHeight;
      if (stash[i] == JuntaItemKind.bill) {
        final bill = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y), width: 26, height: 7),
          const Radius.circular(2),
        );
        canvas
          ..drawRRect(bill, Paint()..color = pistoColors.income)
          ..drawRRect(
            bill,
            Paint()
              ..color = paper.withValues(alpha: .5)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
      } else {
        final coin = Rect.fromCenter(
          center: Offset(x, y),
          width: 19,
          height: 7,
        );
        canvas
          ..drawOval(coin.translate(0, 1.4), Paint()..color = _edge)
          ..drawOval(coin, Paint()..color = ink)
          ..drawOval(
            coin.deflate(2.6),
            Paint()
              ..color = paper.withValues(alpha: .45)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
      }
    }
  }

  /// Una chispa: un rombo pequeño que sube, cae y se apaga.
  void _spark(Canvas canvas, JuntaSpark spark) {
    final t = spark.age / JuntaSpark.life;
    final color = switch (spark.kind) {
      JuntaSparkKind.coin => ink,
      JuntaSparkKind.bill => pistoColors.income,
      JuntaSparkKind.receipt => pistoColors.negative,
      JuntaSparkKind.streak => pistoColors.income,
    };
    final r = (spark.kind == JuntaSparkKind.streak ? 5.0 : 4.0) * (1 - t * .6);
    final diamond = Path()
      ..moveTo(spark.x, spark.y - r)
      ..lineTo(spark.x + r * .7, spark.y)
      ..lineTo(spark.x, spark.y + r)
      ..lineTo(spark.x - r * .7, spark.y)
      ..close();
    canvas.drawPath(
      diamond,
      Paint()..color = color.withValues(alpha: color.a * (1 - t)),
    );
  }

  /// «+L 1.00» que entra un poco más grande, sube y se desvanece, con un borde
  /// del color del fondo para leerse sobre lo que cae.
  void _pop(Canvas canvas, JuntaPop pop) {
    final t = pop.age / JuntaPop.life;
    final amount = pop.amount;
    final sign = amount != null && amount < 0 ? '−' : '+';
    final text =
        pop.label ??
        '$sign${formatAmount(BigInt.from(amount!.abs()), currency)}';
    final color = pop.label != null
        ? ink
        : amount! < 0
        ? pistoColors.negative
        : pistoColors.income;
    // Se ve entero la primera mitad; después se apaga.
    final fade = 1 - Curves.easeIn.transform(((t - .45) / .55).clamp(0.0, 1.0));
    final style = textStyle.copyWith(
      fontSize: (textStyle.fontSize ?? 14) + 2,
      fontWeight: FontWeight.w800,
    );
    final outline = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          foreground: Paint()
            ..color = paper.withValues(alpha: fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeJoin = StrokeJoin.round,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final fill = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: color.withValues(alpha: color.a * fade)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rise = 46 * Curves.easeOutCubic.transform(t);
    final grow =
        1 + .25 * (1 - Curves.easeOutBack.transform(math.min(1, t * 4)));
    canvas
      ..save()
      ..translate(pop.x, pop.y - 30 - rise - fill.height / 2)
      ..scale(grow);
    final origin = Offset(-fill.width / 2, -fill.height / 2);
    outline.paint(canvas, origin);
    fill.paint(canvas, origin);
    canvas.restore();
    outline.dispose();
    fill.dispose();
  }

  @override
  bool shouldRepaint(_JuntaPainter old) =>
      old.model != model ||
      old.ink != ink ||
      old.paper != paper ||
      old.season != season ||
      old.currency != currency ||
      old.round != round;
}
