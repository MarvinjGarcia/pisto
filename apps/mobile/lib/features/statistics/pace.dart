import 'statistics_period.dart';
import 'statistics_repository.dart';

/// Lo acumulado día a día en [range]: el elemento `i` es lo que se llevaba al
/// terminar el día `i + 1`. Los días sin movimientos suman cero, los mande la API
/// o no.
List<BigInt> accumulatedByDay(
  Statistics report,
  String currency,
  StatsRange range, {
  required BigInt Function(SeriesPoint point) value,
}) {
  final perDay = List<BigInt>.filled(range.days, BigInt.zero);
  for (final point in report.seriesFor(currency)) {
    final day = StatsRange(range.from, point.period).days - 1;
    if (day < 0 || day >= perDay.length) continue;
    perDay[day] += value(point);
  }
  var running = BigInt.zero;
  return [for (final amount in perDay) running += amount];
}

/// Junta los tramos de una serie en los periodos que empiezan en [starts]; los
/// que no traen nada quedan en cero.
List<BigInt> amountsByPeriod(
  StatsSpan span,
  List<DateTime> starts,
  List<SeriesPoint> points, {
  required BigInt Function(SeriesPoint point) value,
}) {
  final sums = <DateTime, BigInt>{};
  for (final point in points) {
    final start = periodStart(span, point.period);
    sums[start] = (sums[start] ?? BigInt.zero) + value(point);
  }
  return [for (final start in starts) sums[start] ?? BigInt.zero];
}
