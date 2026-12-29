import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/mascot/mascot.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/row_card.dart';
import 'game_clock.dart';
import 'game_widgets.dart';
import 'games_store.dart';
import 'puzzle.dart';
import 'puzzle_sessions.dart';
import '../../core/widgets/pressable.dart';

/// Lo que se ve al resolver: la mascota celebra, el tiempo, la racha y la
/// semana, y qué jugar después ([next]).
class PuzzleResultView extends StatelessWidget {
  const PuzzleResultView({super.key, required this.win, required this.next});
  final PuzzleWin win;
  final Widget next;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final best = win.best;
    Widget enter(int index, Widget child) =>
        GameRise(index: index, child: child);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        children: [
          Semantics(
            liveRegion: true,
            child: Column(
              children: [
                const PistoMascot(pose: MascotPose.celebrate, size: 148),
                enter(
                  0,
                  Text(
                    win.game.cheer,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.5,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                enter(
                  1,
                  Text.rich(
                    TextSpan(
                      text: 'En ',
                      children: [
                        TextSpan(
                          text: formatClock(win.seconds),
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextSpan(text: ', ${describeHints(win.hints)}.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(color: muted),
                  ),
                ),
                if (win.record && win.previousBest != null) ...[
                  const SizedBox(height: 10),
                  enter(
                    2,
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(
                          PistoTokens.radiusPill,
                        ),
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
              ],
            ),
          ),
          const SizedBox(height: 18),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (value, label, flame)) in [
                  (
                    '${win.streak}',
                    win.streak == 1 ? 'día de racha' : 'días seguidos',
                    true,
                  ),
                  (
                    best == null ? '—' : formatClock(best),
                    win.level == PuzzleLevel.normal
                        ? 'tu mejor tiempo'
                        : 'tu mejor en ${win.level.label}',
                    false,
                  ),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: enter(3 + i, _Figure(value, label, flame: flame)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          WeekDots(week: win.week, today: win.today),
          const SizedBox(height: 22),
          next,
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.value, this.label, {required this.flame});
  final String value, label;
  final bool flame;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MergeSemantics(
      child: GameCard(
        radius: 18,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (flame) ...[
                  Icon(LucideIcons.flame, size: 18, color: scheme.primary),
                  const SizedBox(width: 3),
                ],
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La partida de hoy ya está resuelta: la mascota guiña y ofrece qué más jugar.
class PuzzleSolvedView extends StatelessWidget {
  const PuzzleSolvedView({
    super.key,
    required this.game,
    required this.now,
    required this.next,
  });
  final PuzzleGame game;
  final DateTime now;
  final Widget next;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = GamesStore.instance;
    final seconds = store.solvedToday(game, now) ?? 0;
    final hints = store.hintsToday(game, now);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        children: [
          const PistoMascot(pose: MascotPose.wink, size: 140),
          const SizedBox(height: 8),
          Text(
            'Ya resolviste la de hoy',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Te tomó ${formatClock(seconds)}'
            '${hints == null ? '' : ', ${describeHints(hints)}'}. '
            'Mañana hay una nueva.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          WeekDots(week: store.week(now), today: now.weekday - 1),
          const SizedBox(height: 22),
          next,
        ],
      ),
    );
  }
}

/// Qué jugar después de una partida: la otra de hoy si falta, la libre que se
/// dejó a medias y una libre nueva, en su nivel si el juego los tiene.
class PuzzleNext extends StatelessWidget {
  const PuzzleNext({
    super.key,
    required this.game,
    required this.now,
    required this.onOther,
    required this.onResume,
    required this.onFree,
    required this.onExit,
  });
  final PuzzleGame game;
  final DateTime now;
  final VoidCallback onOther, onResume, onExit;
  final ValueChanged<PuzzleLevel> onFree;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final store = GamesStore.instance;
    final other = store.solvedToday(game.other, now) == null;
    final paused = PuzzleSessions.instance.free(game);
    // El primero manda; los demás acompañan.
    var main = true;
    Widget button(String label, VoidCallback onPressed) {
      final filled = main;
      main = false;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SizedBox(
          width: double.infinity,
          child: filled
              ? FilledButton(onPressed: onPressed, child: _label(label))
              : OutlinedButton(onPressed: onPressed, child: _label(label)),
        ),
      );
    }

    return Column(
      children: [
        if (other) button('Seguir con ${game.other.short} de hoy', onOther),
        if (paused != null)
          button(
            'Seguir la libre que dejaste, al '
            '${(paused.board.progress * 100).round()} %',
            onResume,
          ),
        if (game.levels.length == 1)
          button(
            paused == null ? 'Jugar una libre' : 'Empezar otra libre',
            () => onFree(game.levels.single),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GameCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    paused == null ? 'Jugar una libre' : 'Empezar otra libre',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flex(
                    direction: largeText(context)
                        ? Axis.vertical
                        : Axis.horizontal,
                    crossAxisAlignment: largeText(context)
                        ? CrossAxisAlignment.stretch
                        : CrossAxisAlignment.center,
                    children: [
                      for (final (i, level) in game.levels.indexed) ...[
                        if (i > 0) const SizedBox(width: 8, height: 8),
                        _expandInRow(
                          context,
                          _LevelButton(
                            level: level,
                            // El de la última vez, resaltado.
                            last: level == store.level,
                            onTap: () => onFree(level),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        TextButton(
          onPressed: onExit,
          style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
          child: const Text('Volver'),
        ),
      ],
    );
  }

  /// Con letra grande baja de línea sin pegarse a las orillas del botón.
  static Widget _label(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(text, textAlign: TextAlign.center),
  );

  static Widget _expandInRow(BuildContext context, Widget child) =>
      largeText(context) ? child : Expanded(child: child);
}

class _LevelButton extends StatelessWidget {
  const _LevelButton({
    required this.level,
    required this.last,
    required this.onTap,
  });
  final PuzzleLevel level;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Sinks(
          child: Material(
            color: last ? scheme.primary : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Text(
                    level.label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: last ? scheme.onPrimary : scheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El subtítulo de una partida: de qué día es o qué libre.
String describeSession(PuzzleSession session, {DateTime? now}) =>
    switch (session.day) {
      final day? => 'Partida del día · ${formatDay(day, now: now)}',
      null when session.game.levels.length > 1 =>
        'Partida libre · ${session.level.label}',
      null => 'Partida libre',
    };
