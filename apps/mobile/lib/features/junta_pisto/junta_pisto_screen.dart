import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/brand/junta_pisto.dart';
import '../../core/money_format.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/screen_title.dart';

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
            subtitle: 'El minijuego de la espera, cuando quieras',
          ),
        ),
        if (widget.warmup case final warmup?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _ServerStatus(warmup: warmup),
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
          Text(
            'Mueve la alcancía con el dedo y junta todo lo que puedas en '
            '$seconds segundos.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 20),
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
            mark: Icon(LucideIcons.zap, color: theme.colorScheme.onSurface),
            label:
                '${JuntaPistoModel.streakForDouble} seguidas sin factura: '
                'todo vale doble',
            value: '×2',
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
    final previous = _previous;
    final best = previous == null || _score > previous;
    final message = _score <= 0
        ? 'Esta vez la alcancía quedó vacía.'
        : previous == null
        ? 'Tu primer récord.'
        : best
        ? '¡Nuevo récord! Antes era ${_money(previous)}.'
        : 'Tu récord: ${_money(previous)}.';
    return Center(
      key: const ValueKey('done'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('¡Tiempo!', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('Juntaste', style: theme.textTheme.bodyMedium),
              Text(
                _money(_score),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: best && _score > 0
                      ? PistoColors.of(context).income
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: best && _score > 0 ? FontWeight.w600 : null,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _play,
                child: const Text('Jugar otra vez'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Salir'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cómo va el servidor mientras se juega. Cuando contesta lo dice una vez
/// (con un toque háptico) y ofrece volver; no saca a nadie de la partida.
class _ServerStatus extends StatefulWidget {
  const _ServerStatus({required this.warmup});
  final ServerWarmup warmup;

  @override
  State<_ServerStatus> createState() => _ServerStatusState();
}

class _ServerStatusState extends State<_ServerStatus> {
  late bool _ready = !widget.warmup.sleeping;

  @override
  void initState() {
    super.initState();
    widget.warmup.addListener(_changed);
  }

  @override
  void dispose() {
    widget.warmup.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final ready = !widget.warmup.sleeping;
    if (ready == _ready || !mounted) return;
    if (ready) Haptics.saved();
    setState(() => _ready = ready);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final ready = _ready;
    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: motionDuration(context, PistoMotion.standard),
        curve: PistoMotion.curve,
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: ready
              ? Color.alphaBlend(
                  colors.income.withValues(alpha: .12),
                  scheme.surfaceContainerLowest,
                )
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(
              ready ? LucideIcons.circleCheckBig : LucideIcons.cloudSync,
              size: 20,
              color: ready ? colors.income : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                ready
                    ? 'Pisto ya está listo.'
                    : 'Despertando el servidor… Te avisamos aquí.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: ready ? scheme.onSurface : scheme.onSurfaceVariant,
                  fontWeight: ready ? FontWeight.w600 : null,
                ),
              ),
            ),
            if (ready)
              TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Volver a Pisto'),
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
