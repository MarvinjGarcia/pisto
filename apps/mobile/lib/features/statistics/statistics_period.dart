import 'dart:math' as math;

import '../../core/format.dart';

/// Lo que abarca un periodo. Semana, mes y año se recorren con las barras de
/// arriba; los demás se eligen en los filtros.
enum StatsSpan {
  week,
  month,
  year,
  days30,
  days90,
  custom;

  /// Tiene barras: hay uno antes y otro después.
  bool get steps => this == week || this == month || this == year;

  /// Cuántas barras se ven a la vez.
  int get bars => this == year ? 4 : 6;
}

/// Rango de fechas civiles locales, ambas incluidas.
class StatsRange {
  const StatsRange(this.from, this.to);
  final DateTime from, to;

  int get days => _daysBetween(from, to) + 1;

  /// Hasta un año se pide día a día, para dibujar cómo se fue acumulando. Más
  /// allá solo hacen falta los totales (el servidor no da más de 400 tramos).
  String get granularity => days <= 366 ? 'day' : 'month';

  @override
  bool operator ==(Object other) =>
      other is StatsRange && other.from == from && other.to == to;
  @override
  int get hashCode => Object.hash(from, to);
}

/// El periodo elegido.
class StatsPeriod {
  /// La semana, el mes o el año que empieza en [start].
  const StatsPeriod(this.span, {this.start}) : custom = null;

  /// El que está en curso. No guarda la fecha: al cambiar de mes, «este mes» es
  /// el nuevo.
  const StatsPeriod.current(this.span) : start = null, custom = null;
  const StatsPeriod.custom(StatsRange this.custom)
    : span = StatsSpan.custom,
      start = null;

  final StatsSpan span;
  final DateTime? start;
  final StatsRange? custom;

  @override
  bool operator ==(Object other) =>
      other is StatsPeriod &&
      other.span == span &&
      other.start == start &&
      other.custom == custom;
  @override
  int get hashCode => Object.hash(span, start, custom);
}

DateTime civilDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Días de [from] a [to]. En UTC, para que un cambio de hora no quite ninguno.
int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Primer día de la semana (lunes), el mes o el año de [day].
DateTime periodStart(StatsSpan span, DateTime day) => switch (span) {
  StatsSpan.week => DateTime(day.year, day.month, day.day - (day.weekday - 1)),
  StatsSpan.month => DateTime(day.year, day.month),
  StatsSpan.year => DateTime(day.year),
  _ => civilDay(day),
};

/// El periodo que empieza [by] periodos después del que empieza en [start].
DateTime stepPeriod(StatsSpan span, DateTime start, int by) => switch (span) {
  StatsSpan.week => DateTime(start.year, start.month, start.day + 7 * by),
  StatsSpan.month => DateTime(start.year, start.month + by),
  StatsSpan.year => DateTime(start.year + by),
  _ => start,
};

/// Último día del periodo que empieza en [start].
DateTime periodEnd(StatsSpan span, DateTime start) {
  final next = stepPeriod(span, start, 1);
  return DateTime(next.year, next.month, next.day - 1);
}

/// Los días que cubre [period]: hasta hoy si está en curso.
StatsRange rangeOf(StatsPeriod period, DateTime now) {
  final today = civilDay(now);
  StatsRange last(int days) => StatsRange(
    DateTime(today.year, today.month, today.day - (days - 1)),
    today,
  );
  switch (period.span) {
    case StatsSpan.days30:
      return last(30);
    case StatsSpan.days90:
      return last(90);
    case StatsSpan.custom:
      return period.custom!;
    case StatsSpan.week || StatsSpan.month || StatsSpan.year:
      final start = period.start ?? periodStart(period.span, today);
      final end = periodEnd(period.span, start);
      final running = !today.isBefore(start) && today.isBefore(end);
      return StatsRange(start, running ? today : end);
  }
}

/// Con qué se compara un periodo.
class StatsComparison {
  const StatsComparison({
    required this.toDate,
    required this.whole,
    required this.phrase,
    required this.name,
    required this.length,
  });

  /// El periodo anterior hasta la misma altura (del 1 al 28 de noviembre si hoy
  /// es 28 de diciembre), y entero.
  final StatsRange toDate, whole;

  /// Lo que sigue a «L 1,920 menos que…»: «al 28 de noviembre», «en octubre».
  final String phrase;

  /// Cómo se llama en la gráfica: «noviembre».
  final String name;

  /// Días que ocupa la gráfica: los del más largo de los dos periodos enteros.
  final int length;
}

/// El periodo anterior a [period] y por dónde iba a estas alturas. Semanas,
/// meses y años se comparan con los mismos días del anterior; los demás rangos,
/// con los días de justo antes.
StatsComparison comparisonFor(StatsPeriod period, DateTime now) {
  final range = rangeOf(period, now);
  final span = period.span;
  if (!span.steps) {
    final days = range.days;
    final before = StatsRange(
      DateTime(range.from.year, range.from.month, range.from.day - days),
      DateTime(range.from.year, range.from.month, range.from.day - 1),
    );
    return StatsComparison(
      toDate: before,
      whole: before,
      phrase: days == 1 ? 'el día anterior' : 'en los $days días anteriores',
      name: days == 1 ? 'el día anterior' : 'los $days días anteriores',
      length: days,
    );
  }
  final start = stepPeriod(span, range.from, -1);
  final whole = StatsRange(start, periodEnd(span, start));
  final full = periodEnd(span, range.from);
  final reached = range.to;
  final DateTime cut;
  if (reached == full) {
    // El último día de febrero ya es el mes entero: se compara con enero entero.
    cut = whole.to;
  } else if (span == StatsSpan.week) {
    cut = DateTime(start.year, start.month, start.day + range.days - 1);
  } else {
    // El mismo día; si ese mes no lo tiene (30 de marzo), su último.
    final month = span == StatsSpan.month ? start.month : reached.month;
    cut = DateTime(
      start.year,
      month,
      math.min(reached.day, DateTime(start.year, month + 1, 0).day),
    );
  }
  final toDate = StatsRange(start, cut);
  final entire = toDate == whole;
  // «noviembre» o, si no es de este año, «noviembre 2025».
  final month = formatMonthYear(start, now: now);
  final onDay =
      '${cut.day} de ${formatMonthYear(cut, now: cut)}'
      '${cut.year == now.year ? '' : ' de ${cut.year}'}';
  final running = period.start == null || range.to == civilDay(now);
  final week = running ? 'la semana pasada' : 'la semana anterior';
  return StatsComparison(
    toDate: toDate,
    whole: whole,
    phrase: switch (span) {
      StatsSpan.week => entire ? week : '$week a estas alturas',
      StatsSpan.month => entire ? 'en $month' : 'al $onDay',
      _ => entire ? 'en ${start.year}' : 'al $onDay',
    },
    name: switch (span) {
      StatsSpan.week => week,
      StatsSpan.month => month,
      _ => '${start.year}',
    },
    length: math.max(StatsRange(range.from, full).days, whole.days),
  );
}

/// Los [count] periodos que terminan en el que empieza en [end].
List<DateTime> periodsEndingAt(StatsSpan span, DateTime end, int count) => [
  for (var i = count - 1; i >= 0; i--) stepPeriod(span, end, -i),
];

/// En qué periodo terminan las barras para que se vea [start]. Mientras quepa en
/// las que hay ([end]) no se mueven; si no, queda con periodos a ambos lados.
DateTime barsEndFor(
  StatsSpan span, {
  required DateTime start,
  required DateTime current,
  DateTime? end,
}) {
  DateTime capped(DateTime value) => value.isAfter(current) ? current : value;
  if (end == null) {
    final near = stepPeriod(span, current, -(span.bars - 1));
    return start.isBefore(near) ? capped(stepPeriod(span, start, 1)) : current;
  }
  final first = stepPeriod(span, end, -(span.bars - 1));
  if (start.isBefore(first)) return capped(stepPeriod(span, start, 1));
  if (start.isAfter(end)) {
    return capped(stepPeriod(span, start, span.bars - 2));
  }
  return end;
}

String apiDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

/// «11 sep – 10 oct»; un solo día se escribe una vez.
String formatRange(DateTime from, DateTime to, {DateTime? now}) => from == to
    ? formatDay(from, now: now)
    : '${formatDay(from, now: now)} – ${formatDay(to, now: now)}';

/// «22–28 dic», o «28 dic – 3 ene» cuando cruza de mes. El año solo sale si la
/// semana no empieza en este.
String _formatWeek(DateTime from, DateTime to, DateTime now) {
  final end = formatDay(to, now: from.year == now.year ? to : now);
  return from.month == to.month
      ? '${from.day}–$end'
      : '${formatDay(from, now: from)} – $end';
}

/// El nombre de un periodo: «Diciembre», «Noviembre 2025», «22–28 dic», «2026»,
/// «30 días»…
String periodLabel(StatsPeriod period, DateTime now) {
  final range = rangeOf(period, now);
  switch (period.span) {
    case StatsSpan.week:
      return _formatWeek(
        range.from,
        periodEnd(StatsSpan.week, range.from),
        now,
      );
    case StatsSpan.month:
      final month = formatMonthYear(range.from, now: now);
      return '${month[0].toUpperCase()}${month.substring(1)}';
    case StatsSpan.year:
      return '${range.from.year}';
    case StatsSpan.days30:
      return '30 días';
    case StatsSpan.days90:
      return '90 días';
    case StatsSpan.custom:
      return formatRange(range.from, range.to, now: now);
  }
}

/// Lo que va bajo una barra: «22 dic» (el lunes), «dic» o «2026».
String barLabel(StatsSpan span, DateTime start) => switch (span) {
  StatsSpan.week => formatDay(start, now: start),
  StatsSpan.year => '${start.year}',
  _ => formatMonthShort(start),
};

/// La misma barra para el lector de pantalla.
String barCaption(StatsSpan span, DateTime start, DateTime now) =>
    switch (span) {
      StatsSpan.week =>
        'semana ${_formatWeek(start, periodEnd(span, start), now)}',
      StatsSpan.year => '${start.year}',
      _ => formatMonthYear(start, now: now),
    };

/// Los extremos de la gráfica de un periodo.
(String, String) axisEnds(StatsPeriod period, DateTime now, int length) {
  final range = rangeOf(period, now);
  return switch (period.span) {
    StatsSpan.week => ('lun', 'dom'),
    StatsSpan.month => ('1', '$length'),
    StatsSpan.year => ('ene', 'dic'),
    _ => (formatDay(range.from, now: now), formatDay(range.to, now: now)),
  };
}
