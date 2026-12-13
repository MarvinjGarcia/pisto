import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/brand/junta_pisto.dart';
import '../../core/mascot/mascot.dart';
import '../../core/money_format.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/title_bar.dart';
import '../junta_pisto/junta_pisto_screen.dart';
import 'game_widgets.dart';
import 'games_store.dart';
import 'puzzle_screen.dart';

/// «Juegos», desde «Más» o mientras el servidor despierta: la racha de la
/// semana, las dos partidas del día y Junta pisto.
class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key, this.warmup, this.now});
  final ServerWarmup? warmup;

  /// Para pruebas.
  final DateTime Function()? now;

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  GamesStore get _store => GamesStore.instance;
  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _store.load();
    JuntaPistoModel.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _open(Widget screen) async {
    Haptics.selection();
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => PistoPage(child: screen)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final now = _now;
        final streak = _store.streak(now);
        final cards = <Widget>[
          _StreakCard(
            streak: streak,
            week: _store.week(now),
            playedToday: PuzzleGame.values.any(
              (g) => _store.solvedToday(g, now) != null,
            ),
          ),
          for (final game in PuzzleGame.values)
            _GameCard(
              title: game.title,
              tagline: game.tagline,
              art: switch (game) {
                PuzzleGame.equilibrio => const _EquilibrioArt(),
                PuzzleGame.ruta => const _RutaArt(),
              },
              status: switch (_store.solvedToday(game, now)) {
                final seconds? => (
                  'Resuelta hoy en ${formatClock(seconds)}',
                  true,
                ),
                null => ('Partida del día', false),
              },
              onTap: () =>
                  _open(PuzzleScreen(game: game, warmup: widget.warmup)),
            ),
          _GameCard(
            title: 'Junta pisto',
            tagline: 'Atrapa monedas y billetes en 60 segundos',
            art: const _JuntaArt(),
            status: switch (JuntaPistoModel.record) {
              final record? when record > 0 => (
                'Récord: ${formatAmount(BigInt.from(record), JuntaPistoModel.currency)}',
                false,
              ),
              _ => ('Contrarreloj', false),
            },
            onTap: () => _open(JuntaPistoScreen(warmup: widget.warmup)),
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: ScreenTitle(
                'Juegos',
                subtitle: 'Un rato con tu pisto, sin gastar ni un centavo',
              ),
            ),
            if (widget.warmup case final warmup?)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: ServerStatusBanner(warmup: warmup),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  for (final (i, card) in cards.indexed)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                      child: StaggeredEntry(index: i, child: card),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({
    required this.streak,
    required this.week,
    required this.playedToday,
  });
  final int streak;
  final List<bool> week;
  final bool playedToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title = streak == 0
        ? 'Empieza tu racha'
        : streak == 1
        ? '1 día de racha'
        : '$streak días seguidos';
    final detail = playedToday
        ? '¡Hoy ya jugaste! Vuelve mañana para seguir.'
        : streak == 0
        ? 'Resuelve una partida del día para encenderla.'
        : 'Resuelve una de hoy para no perderla.';
    return GameCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              PistoMascot(
                pose: playedToday ? MascotPose.celebrate : MascotPose.think,
                size: 76,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          LucideIcons.flame,
                          size: 20,
                          color: streak > 0
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          WeekDots(week: week, size: 32),
        ],
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.title,
    required this.tagline,
    required this.art,
    required this.status,
    required this.onTap,
  });
  final String title, tagline;
  final Widget art;
  final (String, bool) status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final (label, done) = status;
    return Material(
      color: gameCardColor(context),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: art,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tagline,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (done) ...[
                          Icon(
                            LucideIcons.circleCheck,
                            size: 15,
                            color: colors.income,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: done ? colors.income : scheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un Equilibrio en miniatura: 3 × 3 monedas que se voltean de vez en cuando.
class _EquilibrioArt extends StatefulWidget {
  const _EquilibrioArt();

  @override
  State<_EquilibrioArt> createState() => _EquilibrioArtState();
}

class _EquilibrioArtState extends State<_EquilibrioArt>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  static const _pattern = [
    true,
    false,
    true,
    false,
    true,
    false,
    true,
    true,
    false,
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = PistoColors.of(context);
    return AnimatedBuilder(
      animation: _spin,
      builder: (context, _) => Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var i = 0; i < 9; i++)
            Builder(
              builder: (context) {
                // La moneda del centro gira; las demás quietas.
                final t = i == 4 ? _spin.value : 0.0;
                final flip = t > .6 && t < .9 ? (t - .6) / .3 : 0.0;
                final income = flip > .5 ? !_pattern[i] : _pattern[i];
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()..rotateY(flip * 3.14159),
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: income ? colors.income : colors.negative,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// La ruta en miniatura: un trazo dorado con tres monedas.
class _RutaArt extends StatelessWidget {
  const _RutaArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      size: const Size(52, 52),
      painter: _RutaArtPainter(
        scheme.primary,
        scheme.onSurface,
        scheme.surface,
      ),
    );
  }
}

class _RutaArtPainter extends CustomPainter {
  _RutaArtPainter(this.gold, this.ink, this.paper);
  final Color gold, ink, paper;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 3;
    Offset c(int col, int row) => Offset(col * s + s / 2, row * s + s / 2);
    final points = [
      c(0, 0),
      c(1, 0),
      c(2, 0),
      c(2, 1),
      c(1, 1),
      c(0, 1),
      c(0, 2),
      c(1, 2),
      c(2, 2),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final (i, at) in [(1, points[0]), (2, points[4]), (3, points[8])]) {
      canvas.drawCircle(at, 7, Paint()..color = ink);
      final text = TextPainter(
        text: TextSpan(
          text: '$i',
          style: TextStyle(
            color: paper,
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RutaArtPainter old) => old.gold != gold || old.ink != ink;
}

/// Junta pisto en miniatura: la alcancía con una moneda que cae.
class _JuntaArt extends StatefulWidget {
  const _JuntaArt();

  @override
  State<_JuntaArt> createState() => _JuntaArtState();
}

class _JuntaArtState extends State<_JuntaArt>
    with SingleTickerProviderStateMixin {
  late final _fall = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _fall.stop();
    } else if (!_fall.isAnimating) {
      _fall.repeat();
    }
  }

  @override
  void dispose() {
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _fall,
      builder: (context, _) {
        final t = Curves.easeIn.transform((_fall.value / .6).clamp(0.0, 1.0));
        final gone = _fall.value > .6;
        return SizedBox(
          width: 52,
          height: 56,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              if (!gone)
                Positioned(
                  top: 2 + 22 * t,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.onSurface, width: 1.5),
                    ),
                  ),
                ),
              Transform.scale(
                scale: gone
                    ? 1 + .08 * (1 - ((_fall.value - .6) / .2).clamp(0.0, 1.0))
                    : 1,
                alignment: Alignment.bottomCenter,
                child: Icon(
                  LucideIcons.piggyBank,
                  size: 32,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
