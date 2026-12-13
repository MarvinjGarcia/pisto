import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/mascot/mascot.dart';
import '../../core/api/server_warmup.dart';
import '../../core/brand/junta_pisto.dart';
import '../../core/money_format.dart';
import '../../core/motion/count_up.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/screen_title.dart';
import '../games/game_widgets.dart';

enum _Phase { intro, playing, done }

/// «Junta pisto» desde «Más» o desde la píldora de espera: el minijuego, en
/// rondas de [round]. Comparte el récord con el de la pantalla de carga.
///
/// Con [warmup] (abierto mientras el servidor despierta) dice arriba cómo va y
/// avisa cuando ya contestó, sin cortar la partida: la persona decide.
class JuntaPistoScreen extends StatefulWidget {
  const JuntaPistoScreen({
    super.key,
    this.round = const Duration(seconds: 60),
    this.random,
    this.warmup,
  });

  final Duration round;
  final ServerWarmup? warmup;

  /// Para pruebas: azar fijo.
  final math.Random? random;

  @override
  State<JuntaPistoScreen> createState() => _JuntaPistoScreenState();
}

class _JuntaPistoScreenState extends State<JuntaPistoScreen> {
  _Phase _phase = _Phase.intro;
  JuntaPistoModel? _model;
  int _rounds = 0;
  int _score = 0;
  int? _previous;

  @override
  void initState() {
    super.initState();
    JuntaPistoModel.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _play() {
    Haptics.selection();
    setState(() {
      _model = JuntaPistoModel(random: widget.random);
      _rounds++;
      _phase = _Phase.playing;
    });
  }

  void _finish(int score) {
    final previous = JuntaPistoModel.saveScore(score);
    if (previous == null || score > previous) Haptics.saved();
    setState(() {
      _score = score;
      _previous = previous;
      _phase = _Phase.done;
    });
  }

  String _money(int minor) =>
      formatAmount(BigInt.from(minor), JuntaPistoModel.currency);

  @override
  Widget build(BuildContext context) {
    final body = switch (_phase) {
      _Phase.intro => _intro(context),
      _Phase.playing => Padding(
        key: ValueKey('round-$_rounds'),
        padding: const EdgeInsets.only(top: 8),
        child: JuntaPistoGame(
          model: _model,
          round: widget.round,
          onFinished: _finish,
        ),
      ),
      _Phase.done => _done(context),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: ScreenTitle(
            'Junta pisto',
            subtitle: 'Contrarreloj: junta todo lo que puedas',
          ),
        ),
        if (widget.warmup case final warmup?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: ServerStatusBanner(warmup: warmup),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: motionDuration(context, PistoMotion.standard),
            // Las reglas arriba, bajo el título; el resultado, centrado (Center).
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: body,
          ),
        ),
      ],
    );
  }

  Widget _intro(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final record = JuntaPistoModel.record;
    final seconds = widget.round.inSeconds;
    final still = reduceMotion(context);
    return SingleChildScrollView(
      key: const ValueKey('intro'),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // La mascota invita a jugar; las reglas, en su tarjeta blanca.
          const Center(
            child: PistoMascot(pose: MascotPose.celebrate, size: 120),
          ),
          const SizedBox(height: 8),
          Text(
            'Mueve la alcancía con el dedo y junta todo lo que puedas en '
            '$seconds segundos.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(height: 1.35),
          ),
          const SizedBox(height: 20),
          Material(
            // Material, no caja: las filas tocables pintan su tinta encima.
            color: theme.brightness == Brightness.dark
                ? theme.colorScheme.surfaceContainerHigh
                : theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Column(
                children: [
                  _Rule(
                    mark: const _CoinMark(),
                    label: 'Moneda',
                    value: '+${_money(JuntaPistoModel.coinValue)}',
                  ),
                  _Rule(
                    mark: const _BillMark(),
                    label: 'Billete',
                    value: '+${_money(JuntaPistoModel.billValue)}',
                  ),
                  _Rule(
                    mark: Icon(
                      LucideIcons.receiptText,
                      color: PistoColors.of(context).negative,
                    ),
                    label: 'Factura: resta y corta la racha',
                    value: '−${_money(-JuntaPistoModel.receiptValue)}',
                    negative: true,
                  ),
                  _Rule(
                    mark: Icon(
                      LucideIcons.zap,
                      color: theme.colorScheme.onSurface,
                    ),
                    label:
                        '${JuntaPistoModel.streakForDouble} seguidas sin factura: '
                        'todo vale doble',
                    value: '×2',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (record != null)
            Text(
              'Tu récord: ${_money(record)}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
          const SizedBox(height: 16),
          if (still)
            Text(
              'Este juego necesita animaciones. Para jugar, desactiva «Quitar '
              'animaciones» en los ajustes de accesibilidad del teléfono.',
              textAlign: TextAlign.center,
              style: muted,
            )
          else
            FilledButton(onPressed: _play, child: const Text('Jugar')),
        ],
      ),
    );
  }

  Widget _done(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final previous = _previous;
    final empty = _score <= 0;
    final record = !empty && (previous == null || _score > previous);
    final message = empty
        ? 'Esta vez la alcancía quedó vacía. ¡Cuidado con las facturas!'
        : previous == null
        ? 'Tu primer récord. Ahora a superarlo.'
        : record
        ? 'Antes era ${_money(previous)}.'
        : 'Te faltaron ${_money(previous - _score)} para tu récord.';
    final best = record ? _score : previous;
    Widget enter(int index, Widget child) =>
        GameRise(index: index, child: child);
    return SingleChildScrollView(
      key: const ValueKey('done'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Semantics(
        liveRegion: true,
        child: Column(
          children: [
            PistoMascot(
              pose: empty
                  ? MascotPose.sleep
                  : record
                  ? MascotPose.celebrate
                  : MascotPose.wink,
              size: 160,
            ),
            enter(
              0,
              Text(
                '¡Tiempo!',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            enter(
              1,
              CountUp(
                value: BigInt.from(_score < 0 ? 0 : _score),
                duration: motionDuration(
                  context,
                  const Duration(milliseconds: 1100),
                ),
                builder: (context, shown) => Text(
                  _score < 0 ? _money(_score) : _money(shown.toInt()),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (record && previous != null) ...[
              const SizedBox(height: 8),
              enter(
                2,
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '¡Nuevo récord!',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            enter(
              3,
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                for (final (i, (value, label, color)) in [
                  (
                    best == null ? '—' : _money(best),
                    'tu récord',
                    scheme.onSurface,
                  ),
                  (
                    '$_rounds',
                    _rounds == 1 ? 'partida' : 'partidas',
                    scheme.onSurface,
                  ),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: enter(
                      4 + i,
                      GameCard(
                        radius: 18,
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 8,
                        ),
                        child: Column(
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                value,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _play,
                child: const Text('Jugar otra vez'),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Volver'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Una línea de las reglas: lo que cae, qué es y cuánto vale.
class _Rule extends StatelessWidget {
  const _Rule({
    required this.mark,
    required this.label,
    required this.value,
    this.negative = false,
  });
  final Widget mark;
  final String label, value;
  final bool negative;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PistoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(width: 44, child: Center(child: mark)),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
          const SizedBox(width: 12),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              color: negative ? colors.negative : colors.income,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// La moneda del juego: el punto de la i, tinta con un canto claro.
class _CoinMark extends StatelessWidget {
  const _CoinMark();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 15,
        height: 15,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: theme.scaffoldBackgroundColor.withValues(alpha: .55),
            width: 1.6,
          ),
        ),
      ),
    );
  }
}

/// El billete del juego, en el verde de los ingresos.
class _BillMark extends StatelessWidget {
  const _BillMark();

  @override
  Widget build(BuildContext context) {
    final paper = Theme.of(context).scaffoldBackgroundColor;
    return Container(
      width: 36,
      height: 20,
      decoration: BoxDecoration(
        color: PistoColors.of(context).income,
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: paper.withValues(alpha: .75),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
