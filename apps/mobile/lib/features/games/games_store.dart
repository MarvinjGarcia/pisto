import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/mascot/achievements.dart';
import 'puzzle.dart';

export 'puzzle.dart' show PuzzleGame, PuzzleLevel;

/// Lo que quedó de una partida ganada.
class PuzzleWin {
  const PuzzleWin({
    required this.game,
    required this.day,
    required this.level,
    required this.seconds,
    required this.hints,
    required this.previousBest,
    required this.streak,
    required this.week,
    required this.today,
  });
  final PuzzleGame game;

  /// El día de su partida; `null` si fue una libre.
  final DateTime? day;
  final PuzzleLevel level;
  final int seconds, hints;

  /// El mejor tiempo en ese nivel antes de esta partida (`null` la primera vez).
  final int? previousBest;

  /// Días seguidos con alguna partida del día resuelta.
  final int streak;

  /// De lunes a domingo de esta semana: si ese día se resolvió alguna.
  final List<bool> week;

  /// El día de la semana en que se resolvió (0 = lunes).
  final int today;

  bool get daily => day != null;

  /// Con pistas no cuenta como mejor tiempo.
  bool get record =>
      hints == 0 && (previousBest == null || seconds < previousBest!);
  int? get best => record ? seconds : previousBest;
}

/// Racha, mejores tiempos y partidas del día resueltas, en este teléfono.
/// La racha cuenta días con al menos una partida del día resuelta; si hoy
/// todavía no, sigue viva con la de ayer.
class GamesStore extends ChangeNotifier {
  GamesStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  static final instance = GamesStore();
  static const _key = 'pisto.games';

  /// Los días que se guardan aunque ya no cuenten para la racha.
  static const _keptDays = 60;

  final Future<SharedPreferences> Function() _prefs;

  /// Juego → días (aaaa-mm-dd) con su partida del día resuelta → segundos.
  final Map<PuzzleGame, Map<String, int>> _daily = {
    for (final game in PuzzleGame.values) game: {},
  };

  /// Las pistas de esas partidas. Las de antes de contarlas no están.
  final Map<PuzzleGame, Map<String, int>> _hints = {
    for (final game in PuzzleGame.values) game: {},
  };
  final Map<(PuzzleGame, PuzzleLevel), int> _best = {};
  final Set<PuzzleGame> _known = {};
  int _bestStreak = 0;
  PuzzleLevel _level = PuzzleLevel.normal;
  Future<void>? _loading;

  Future<void> load() => _loading ??= _read();

  static String _bestKey(PuzzleLevel level) =>
      level == PuzzleLevel.normal ? 'best' : 'best.${level.name}';

  Future<void> _read() async {
    try {
      final raw = (await _prefs()).getString(_key);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        Map<String, int> days(Object? map) => {
          for (final e in (map as Map<String, dynamic>? ?? const {}).entries)
            e.key: (e.value as num).toInt(),
        };
        for (final game in PuzzleGame.values) {
          final entry = data[game.name] as Map<String, dynamic>?;
          if (entry == null) continue;
          _daily[game] = days(entry['days']);
          _hints[game] = days(entry['hints']);
          for (final level in game.levels) {
            final best = entry[_bestKey(level)];
            if (best is num) _best[(game, level)] = best.toInt();
          }
          // Quien ya resolvió alguna sabe jugar, aunque sea de antes.
          if (entry['known'] == true ||
              _daily[game]!.isNotEmpty ||
              entry['best'] != null) {
            _known.add(game);
          }
        }
        _bestStreak = (data['bestStreak'] as num?)?.toInt() ?? 0;
        _level =
            PuzzleLevel.values.asNameMap()[data['level']] ?? PuzzleLevel.normal;
      }
    } catch (_) {
      // Datos dañados: se empieza de cero, sin romper la app.
    }
    _bestStreak = math.max(_bestStreak, _longest(_anyDay));
    notifyListeners();
  }

  Future<void> _save() async {
    // Los últimos días y, si la racha viene de antes, todos los suyos.
    final days = _anyDay.toList()..sort();
    var from = '';
    if (days.isNotEmpty) {
      final last = DateTime.parse(days.last);
      final int kept = math.max(
        _keptDays,
        Achievements.streakEnding(last, days.toSet()),
      );
      from = Achievements.dayKey(
        DateTime(last.year, last.month, last.day - kept + 1),
      );
    }
    Map<String, int> recent(Map<String, int> map) => {
      for (final e in map.entries)
        if (e.key.compareTo(from) >= 0) e.key: e.value,
    };
    try {
      await (await _prefs()).setString(
        _key,
        jsonEncode({
          for (final game in PuzzleGame.values)
            game.name: {
              'days': recent(_daily[game]!),
              'hints': recent(_hints[game]!),
              for (final level in game.levels)
                _bestKey(level): ?_best[(game, level)],
              if (_known.contains(game)) 'known': true,
            },
          'bestStreak': _bestStreak,
          'level': _level.name,
        }),
      );
    } catch (_) {}
  }

  int? best(PuzzleGame game, [PuzzleLevel level = PuzzleLevel.normal]) =>
      _best[(game, level)];

  /// La racha más larga que se ha tenido.
  int get bestStreak => _bestStreak;

  /// El nivel de la última partida libre que se empezó.
  PuzzleLevel get level => _level;

  /// Si ya se jugó alguna vez a [game]: no hace falta explicarlo otra vez.
  bool knows(PuzzleGame game) => _known.contains(game);

  Future<void> meet(PuzzleGame game) async {
    await load();
    if (_known.add(game)) await _save();
  }

  Future<void> useLevel(PuzzleLevel level) async {
    await load();
    if (level == _level) return;
    _level = level;
    await _save();
  }

  /// Segundos de la partida del día de hoy, si ya se resolvió.
  int? solvedToday(PuzzleGame game, DateTime now) =>
      _daily[game]![Achievements.dayKey(now)];

  /// Las pistas que se usaron en ella (`null` si no se sabe).
  int? hintsToday(PuzzleGame game, DateTime now) =>
      _hints[game]![Achievements.dayKey(now)];

  Set<String> get _anyDay => {for (final days in _daily.values) ...days.keys};

  static int _longest(Set<String> days) {
    var longest = 0;
    for (final key in days) {
      final day = DateTime.tryParse(key);
      if (day == null) continue;
      // Solo desde el último día de cada racha: así se cuenta una vez.
      final next = DateTime(day.year, day.month, day.day + 1);
      if (days.contains(Achievements.dayKey(next))) continue;
      longest = math.max(longest, Achievements.streakEnding(day, days));
    }
    return longest;
  }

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

  /// Anota una partida ganada. [day] es el día de la partida, no el de ahora: la
  /// de ayer terminada pasada la medianoche cuenta para ayer. Sin [day] fue libre.
  Future<PuzzleWin> recordWin(
    PuzzleGame game, {
    required DateTime? day,
    required int seconds,
    required int hints,
    required DateTime now,
    PuzzleLevel level = PuzzleLevel.normal,
  }) async {
    await load();
    final previous = _best[(game, level)];
    // Con pistas cuenta como resuelta, pero no como mejor tiempo.
    if (hints == 0 && (previous == null || seconds < previous)) {
      _best[(game, level)] = seconds;
    }
    _known.add(game);
    if (day != null) {
      final key = Achievements.dayKey(day);
      final before = _daily[game]![key];
      if (before == null || seconds < before) {
        _daily[game]![key] = seconds;
        _hints[game]![key] = hints;
      }
      _bestStreak = math.max(_bestStreak, _longest(_anyDay));
    }
    notifyListeners();
    await _save();
    return PuzzleWin(
      game: game,
      day: day,
      level: level,
      seconds: seconds,
      hints: hints,
      previousBest: previous,
      streak: streak(now),
      week: week(now),
      today: now.weekday - 1,
    );
  }

  @visibleForTesting
  void reset() {
    for (final game in PuzzleGame.values) {
      _daily[game] = {};
      _hints[game] = {};
    }
    _best.clear();
    _known.clear();
    _bestStreak = 0;
    _level = PuzzleLevel.normal;
    _loading = null;
  }
}
