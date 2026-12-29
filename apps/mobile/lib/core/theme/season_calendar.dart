import 'tokens.g.dart';

/// El Domingo de Resurrección de [year] (calendario gregoriano, algoritmo
/// anónimo de Meeus/Jones/Butcher).
DateTime easterSunday(int year) {
  final a = year % 19;
  final b = year ~/ 100;
  final c = year % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31;
  final day = ((h + l - 7 * m + 114) % 31) + 1;
  return DateTime(year, month, day);
}

/// ¿[season] está activa el día [now]? Las fechas fijas pueden cruzar el año
/// (Navidad: del 1 de diciembre al 6 de enero). Cuenta el día completo.
bool seasonIsActive(PistoSeasonTokens season, DateTime now) {
  final day = DateTime(now.year, now.month, now.day);
  final before = season.easterBefore, after = season.easterAfter;
  if (before != null && after != null) {
    final easter = easterSunday(day.year);
    final from = easter.subtract(Duration(days: before));
    final to = easter.add(Duration(days: after));
    return !day.isBefore(from) && !day.isAfter(to);
  }
  final key = day.month * 100 + day.day;
  final from = season.fromMonth! * 100 + season.fromDay!;
  final to = season.toMonth! * 100 + season.toDay!;
  return from <= to ? key >= from && key <= to : key >= from || key <= to;
}

/// La temporada activa el día [now], o `null` si no hay ninguna. Si dos
/// coincidieran, manda la primera de la lista.
PistoSeasonTokens? activeSeason(DateTime now) {
  for (final season in PistoTokens.seasons) {
    if (seasonIsActive(season, now)) return season;
  }
  return null;
}

/// El último día de [season], estando activa el día [now].
DateTime seasonEnds(PistoSeasonTokens season, DateTime now) {
  if (season.easterAfter case final after?) {
    final easter = easterSunday(now.year);
    return DateTime(easter.year, easter.month, easter.day + after);
  }
  final end = DateTime(now.year, season.toMonth!, season.toDay!);
  // Navidad termina el año que viene.
  return end.isBefore(DateTime(now.year, now.month, now.day))
      ? DateTime(now.year + 1, season.toMonth!, season.toDay!)
      : end;
}

/// «6 de enero».
String dayAndMonth(DateTime date) =>
    '${date.day} de ${_months[date.month - 1]}';

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
