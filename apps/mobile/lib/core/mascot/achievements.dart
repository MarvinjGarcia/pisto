import 'package:shared_preferences/shared_preferences.dart';

/// Los logros pequeños que se celebran una sola vez: una semana registrando
/// todos los días, un mes que cerró en verde, la llegada de una temporada. Se
/// guardan en este teléfono; no son puntos ni rachas que castiguen.
class Achievements {
  Achievements({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  static final instance = Achievements();

  static const _claimedKey = 'pisto.achievements';
  static const _daysKey = 'pisto.achievement-days';

  /// Días seguidos que merecen celebrarse.
  static const streakGoal = 7;

  final Future<SharedPreferences> Function() _prefs;

  /// `true` la primera vez que se pide [key]; después, siempre `false`.
  Future<bool> claim(String key) async {
    try {
      final prefs = await _prefs();
      final claimed = prefs.getStringList(_claimedKey) ?? const <String>[];
      if (claimed.contains(key)) return false;
      // Solo los últimos, para que la lista no crezca sin fin.
      final next = [...claimed, key];
      await prefs.setStringList(
        _claimedKey,
        next.length > 60 ? next.sublist(next.length - 60) : next,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Anota que hoy se registró algo y devuelve cuántos días seguidos van,
  /// contando hoy.
  Future<int> recordDay(DateTime now) async {
    try {
      final prefs = await _prefs();
      final days = {...?prefs.getStringList(_daysKey), dayKey(now)};
      final sorted = days.toList()..sort();
      final kept = sorted.length > 14
          ? sorted.sublist(sorted.length - 14)
          : sorted;
      await prefs.setStringList(_daysKey, kept);
      return streakEnding(now, kept.toSet());
    } catch (_) {
      return 0;
    }
  }

  static String dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  /// Días seguidos en [days] que terminan en [day] (incluido).
  static int streakEnding(DateTime day, Set<String> days) {
    var count = 0;
    var cursor = DateTime(day.year, day.month, day.day);
    while (days.contains(dayKey(cursor))) {
      count++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    return count;
  }
}
