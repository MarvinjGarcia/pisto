import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/mascot/achievements.dart';
import 'equilibrio/equilibrio_puzzle.dart';
import 'puzzle_seed.dart';
import 'ruta/ruta_puzzle.dart';

/// Los rompecabezas con partida del día.
enum PuzzleGame {
  equilibrio('Equilibrio', 'Cuadra ingresos y gastos', '¡Cuadró!'),
  ruta('La ruta del pisto', 'Junta las monedas en orden', '¡Ruta completa!');

  const PuzzleGame(this.title, this.tagline, this.cheer);
  final String title, tagline, cheer;
}

/// Lo que quedó de una partida ganada.
class PuzzleWin {
  const PuzzleWin({
    required this.game,
    required this.daily,
    required this.seconds,
    required this.hints,
    required this.previousBest,
    required this.streak,
    required this.week,
  });
  final PuzzleGame game;
  final bool daily;
  final int seconds, hints;

  /// El mejor tiempo antes de esta partida (`null` la primera vez).
  final int? previousBest;

  /// Días seguidos con alguna partida del día resuelta.
  final int streak;

  /// De lunes a domingo de esta semana: si ese día se resolvió alguna.
  final List<bool> week;

  bool get record => previousBest == null || seconds < previousBest!;
}

/// Racha, mejores tiempos y partidas del día resueltas, en este teléfono.
/// La racha cuenta días con al menos una partida del día resuelta; si hoy
/// todavía no, sigue viva con la de ayer.
class GamesStore extends ChangeNotifier {
  GamesStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  static final instance = GamesStore();
  static const _key = 'pisto.games';

  final Future<SharedPreferences> Function() _prefs;

  /// Juego → días (aaaa-mm-dd) con su partida del día resuelta → segundos.
  final Map<PuzzleGame, Map<String, int>> _daily = {
    for (final game in PuzzleGame.values) game: {},
  };
  final Map<PuzzleGame, int> _best = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    try {
      final raw = (await _prefs()).getString(_key);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        for (final game in PuzzleGame.values) {
          final entry = data[game.name] as Map<String, dynamic>?;
          if (entry == null) continue;
          final days = entry['days'] as Map<String, dynamic>? ?? const {};
          _daily[game] = {
            for (final e in days.entries) e.key: (e.value as num).toInt(),
          };
          final best = entry['best'];
          if (best is num) _best[game] = best.toInt();
        }
      }
    } catch (_) {
      // Datos dañados: se empieza de cero, sin romper la app.
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      await (await _prefs()).setString(
        _key,
        jsonEncode({
          for (final game in PuzzleGame.values)
            game.name: {
              // Solo los últimos 60 días: suficiente para la racha.
              'days': Map.fromEntries(
                (_daily[game]!.entries.toList()
                      ..sort((a, b) => a.key.compareTo(b.key)))
                    .reversed
                    .take(60),
              ),
              if (_best[game] != null) 'best': _best[game],
            },
        }),
      );
    } catch (_) {}
  }

  int? best(PuzzleGame game) => _best[game];

  /// Segundos de la partida del día de hoy, si ya se resolvió.
  int? solvedToday(PuzzleGame game, DateTime now) =>
      _daily[game]![Achievements.dayKey(now)];

  Set<String> get _anyDay => {for (final days in _daily.values) ...days.keys};

  int streak(DateTime now) {
    final days = _anyDay;
    final today = Achievements.streakEnding(now, days);
    if (today > 0) return today;
    return Achievements.streakEnding(
      DateTime(now.year, now.month, now.day - 1),
      days,
    );
  }

  List<bool> week(DateTime now) {
    final days = _anyDay;
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    return [
      for (var i = 0; i < 7; i++)
        days.contains(
          Achievements.dayKey(
            DateTime(monday.year, monday.month, monday.day + i),
          ),
        ),
    ];
  }

  Future<PuzzleWin> recordWin(
    PuzzleGame game, {
    required bool daily,
    required int seconds,
    required int hints,
    required DateTime now,
  }) async {
    final previous = _best[game];
    // Con pistas cuenta como resuelta, pero no como mejor tiempo.
    if (hints == 0 && (previous == null || seconds < previous)) {
      _best[game] = seconds;
    }
    if (daily) {
      final key = Achievements.dayKey(now);
      final before = _daily[game]![key];
      _daily[game]![key] = before == null ? seconds : math.min(before, seconds);
    }
    notifyListeners();
    await _save();
    return PuzzleWin(
      game: game,
      daily: daily,
      seconds: seconds,
      hints: hints,
      previousBest: previous,
      streak: streak(now),
      week: week(now),
    );
  }

  @visibleForTesting
  void reset() {
    for (final days in _daily.values) {
      days.clear();
    }
    _best.clear();
    _loaded = false;
  }
}

/// Las partidas del día en curso mientras la app está abierta: empezar en la
/// espera del arranque y seguir en Más da la misma partida, donde quedó.
class PuzzleSessions {
  PuzzleSessions._();

  static String? _day;
  static EquilibrioBoard? _equilibrio;
  static RutaBoard? _ruta;
  static final Map<PuzzleGame, Duration> _elapsed = {};

  static void _roll(DateTime now) {
    final key = Achievements.dayKey(now);
    if (_day == key) return;
    _day = key;
    _equilibrio = null;
    _ruta = null;
    _elapsed.clear();
  }

  static EquilibrioBoard equilibrio(DateTime now) {
    _roll(now);
    return _equilibrio ??= EquilibrioBoard(
      EquilibrioPuzzle.generate(dailyRandom('equilibrio', now)),
    );
  }

  static RutaBoard ruta(DateTime now) {
    _roll(now);
    return _ruta ??= RutaBoard(RutaPuzzle.generate(dailyRandom('ruta', now)));
  }

  /// El tiempo ya jugado en la partida del día (para seguir el reloj).
  static Duration elapsed(PuzzleGame game) => _elapsed[game] ?? Duration.zero;
  static void keepElapsed(PuzzleGame game, Duration value) =>
      _elapsed[game] = value;

  /// Una partida del día ya ganada se cambia por una nueva al volver a jugar.
  static void finish(PuzzleGame game) {
    switch (game) {
      case PuzzleGame.equilibrio:
        _equilibrio = null;
      case PuzzleGame.ruta:
        _ruta = null;
    }
    _elapsed.remove(game);
  }

  @visibleForTesting
  static void reset() {
    _day = null;
    _equilibrio = null;
    _ruta = null;
    _elapsed.clear();
  }
}
