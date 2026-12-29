import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/brand/junta_pisto.dart';
import '../../core/mascot/mascot.dart';
import '../../core/money_format.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/title_bar.dart';
import '../junta_pisto/junta_pisto_screen.dart';
import '../settings/group_title.dart';
import 'daily_tile.dart';
import 'game_clock.dart';
import 'game_widgets.dart';
import 'games_store.dart';
import 'puzzle_screen.dart';
import 'puzzle_sessions.dart';
import '../../core/widgets/pressable.dart';
import '../../core/motion/page_transitions.dart';

/// «Juegos», desde «Más» o mientras el servidor despierta: la racha de la
/// semana, las dos partidas de hoy con su tablero como está, Junta pisto y tus
/// marcas.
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
    Future.wait([
      _store.load(),
      PuzzleSessions.instance.load(),
      JuntaPistoModel.load(),
    ]).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _open(Widget screen) async {
    Haptics.selection();
    // La partida nace de la tarjeta que se tocó.
    await Navigator.of(context)
        .push(pistoPageRoute<void>((_) => PistoPage(child: screen)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final now = _now;
        final tiles = [
          for (final game in PuzzleGame.values)
            DailyTile(
              session: PuzzleSessions.instance.daily(game, now),
              seconds: _store.solvedToday(game, now),
              hints: _store.hintsToday(game, now),
              onTap: () => _open(
                PuzzleScreen(
                  game: game,
                  warmup: widget.warmup,
                  now: widget.now,
                ),
              ),
            ),
        ];
        final best = [for (final g in PuzzleGame.values) (g, _store.best(g))];
        final sections = <(double, Widget)>[
          (
            0,
            _StreakCard(
              streak: _store.streak(now),
              week: _store.week(now),
              today: now.weekday - 1,
              missing: [
                for (final game in PuzzleGame.values)
                  if (_store.solvedToday(game, now) == null) game,
              ],
            ),
          ),
          (22, const GroupTitle('Las de hoy')),
          (0, _Pair(tiles)),
          (
            12,
            _JuntaCard(
              onTap: () => _open(JuntaPistoScreen(warmup: widget.warmup)),
            ),
          ),
          if (_store.bestStreak > 0 || best.any((b) => b.$2 != null)) ...[
            (22, const GroupTitle('Tus marcas')),
            (
              0,
              _Marks([
                (
                  _store.bestStreak == 1
                      ? '1 día'
                      : '${_store.bestStreak} días',
                  'Mejor racha',
                ),
                for (final (game, seconds) in best)
                  (seconds == null ? '—' : formatClock(seconds), game.short),
              ]),
            ),
          ],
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
                  for (final (i, (gap, child)) in sections.indexed)
                    Padding(
                      padding: EdgeInsets.only(top: gap),
                      child: StaggeredEntry(index: i, child: child),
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

/// Las dos de hoy, lado a lado y del mismo alto; con letra grande, una debajo
/// de la otra.
class _Pair extends StatelessWidget {
  const _Pair(this.tiles);
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => largeText(context)
      ? Column(
          children: [
            for (final (i, tile) in tiles.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                child: tile,
              ),
          ],
        )
      : IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, tile) in tiles.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: tile),
              ],
            ],
          ),
        );
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({
    required this.streak,
    required this.week,
    required this.today,
    required this.missing,
  });
  final int streak, today;
  final List<bool> week;

  /// Las de hoy que aún no se resuelven.
  final List<PuzzleGame> missing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final counts = missing.length < PuzzleGame.values.length;
    final title = streak == 0
        ? 'Empieza tu racha'
        : streak == 1
        ? '1 día de racha'
        : '$streak días seguidos';
    final detail = missing.isEmpty
        ? '¡Las dos de hoy, resueltas! Mañana hay nuevas.'
        : counts
        ? 'Hoy ya cuenta. Te falta ${missing.single.short}.'
        : streak == 0
        ? 'Resuelve una partida de hoy para encenderla.'
        : 'Resuelve una de hoy para no perderla.';
    return GameCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              PistoMascot(
                pose: counts ? MascotPose.celebrate : MascotPose.think,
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
          WeekDots(week: week, today: today, size: 32),
        ],
      ),
    );
  }
}

/// Junta pisto, en una fila: no tiene partida del día.
class _JuntaCard extends StatelessWidget {
  const _JuntaCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final record = JuntaPistoModel.record;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Sinks(
          child: Material(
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
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withValues(
                          alpha: .7,
                        ),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      alignment: Alignment.center,
                      child: const _JuntaArt(),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Junta pisto',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            record != null && record > 0
                                ? 'Récord: ${formatAmount(BigInt.from(record), JuntaPistoModel.currency)}'
                                : 'Atrapa monedas en 60 segundos',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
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
          ),
        ),
      ),
    );
  }
}

/// La mejor racha y el mejor tiempo de cada juego, en una tarjeta. Con letra
/// grande, uno por renglón.
class _Marks extends StatelessWidget {
  const _Marks(this.marks);
  final List<(String value, String label)> marks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final large = largeText(context);
    Widget mark(String value, String label) {
      final number = Text(
        value,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      final name = Text(
        label,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      );
      return MergeSemantics(
        child: large
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: 12),
                    number,
                  ],
                ),
              )
            : Column(children: [number, const SizedBox(height: 1), name]),
      );
    }

    return GameCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: large
          ? Column(children: [for (final (v, l) in marks) mark(v, l)])
          : Row(
              children: [
                for (final (v, l) in marks) Expanded(child: mark(v, l)),
              ],
            ),
    );
  }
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
                  child: const JuntaItemMark(JuntaItemKind.coin, scale: .62),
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
