import '../../core/format.dart';

/// Periodos rápidos de Estadísticas.
enum StatsPeriod {
  days7,
  days30,
  thisMonth,
  lastMonth,
  days90,
  thisYear,
  custom,
}

String periodName(StatsPeriod period) => switch (period) {
  StatsPeriod.days7 => '7 días',
  StatsPeriod.days30 => '30 días',
  StatsPeriod.thisMonth => 'Este mes',
  StatsPeriod.lastMonth => 'Mes anterior',
  StatsPeriod.days90 => '90 días',
  StatsPeriod.thisYear => 'Este año',
  StatsPeriod.custom => 'Otro…',
};

/// Rango de fechas civiles locales, ambas incluidas.
class StatsRange {
  const StatsRange(this.from, this.to);
  final DateTime from, to;

  int get days =>
      DateTime.utc(
        to.year,
        to.month,
        to.day,
      ).difference(DateTime.utc(from.year, from.month, from.day)).inDays +
      1;

  /// Tramo de las barras: diario hasta un mes, semanal hasta ~4 meses y
  /// mensual después, para que nunca haya más de ~31 barras.
  String get granularity => days <= 31
      ? 'day'
      : days <= 120
      ? 'week'
      : 'month';
}

StatsRange rangeFor(StatsPeriod period, DateTime now, {StatsRange? custom}) {
  final today = DateTime(now.year, now.month, now.day);
  switch (period) {
    case StatsPeriod.days7:
      return StatsRange(
        DateTime(today.year, today.month, today.day - 6),
        today,
      );
    case StatsPeriod.days30:
      return StatsRange(
        DateTime(today.year, today.month, today.day - 29),
        today,
      );
    case StatsPeriod.days90:
      return StatsRange(
        DateTime(today.year, today.month, today.day - 89),
        today,
      );
    case StatsPeriod.thisMonth:
      return StatsRange(DateTime(today.year, today.month), today);
    case StatsPeriod.lastMonth:
      return StatsRange(
        DateTime(today.year, today.month - 1),
        DateTime(today.year, today.month, 0),
      );
    case StatsPeriod.thisYear:
      return StatsRange(DateTime(today.year), today);
    case StatsPeriod.custom:
      return custom ?? StatsRange(DateTime(today.year, today.month), today);
  }
}

String apiDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

/// «11 sep – 10 oct»; un solo día se escribe una vez.
String formatRange(DateTime from, DateTime to) =>
    from == to ? formatDay(from) : '${formatDay(from)} – ${formatDay(to)}';

/// Rótulo del eje X de un tramo que empieza en [start].
String axisLabel(DateTime start, String granularity) => switch (granularity) {
  'day' => '${start.day}',
  'week' => formatDay(start, now: start),
  _ => formatMonthShort(start),
};

/// Texto completo de un tramo para la lectura bajo la gráfica.
String periodCaption(DateTime start, String granularity) =>
    switch (granularity) {
      'day' => formatWeekday(start),
      'week' => 'Semana del ${formatDay(start)}',
      _ => formatMonthYear(start),
    };
