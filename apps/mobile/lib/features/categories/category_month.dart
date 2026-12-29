import '../statistics/statistics_period.dart';
import '../statistics/statistics_repository.dart';

/// Lo que se movió en unos días, categoría por categoría.
class CategoryMonth {
  CategoryMonth(this.report, String preferred)
    : currency = report.totalsFor(preferred) != null || report.totals.isEmpty
          ? preferred
          : report.totals.first.currency;

  /// Lo de este mes hasta hoy, igual que en Estadísticas.
  static StatsRange current(DateTime now) =>
      rangeOf(const StatsPeriod.current(StatsSpan.month), now);

  /// El mes pasado hasta el mismo día.
  static StatsComparison before(DateTime now) =>
      comparisonFor(const StatsPeriod.current(StatsSpan.month), now);

  static Future<CategoryMonth> load(
    StatisticsRepository repository,
    String workspace,
    StatsRange range, {
    required String currency,
  }) async => CategoryMonth(
    await repository.statistics(workspace, {
      'from': apiDate(range.from),
      'to': apiDate(range.to),
      'granularity': 'month',
    }),
    currency,
  );

  final Statistics report;

  /// La que va en grande: la del espacio o, si no se usó, otra que sí.
  final String currency;

  BigInt total(String kind) {
    final totals = report.totalsFor(currency);
    if (totals == null) return BigInt.zero;
    return kind == 'income' ? totals.income : totals.expense;
  }

  /// Lo de una categoría, un renglón por moneda y delante la que va en grande.
  /// Con [id] nulo, lo que no tiene categoría.
  List<CategoryTotal> of(String? id, String kind) =>
      report.categories
          .where((row) => row.id == id && row.kind == kind)
          .toList()
        ..sort((a, b) {
          if ((a.currency == currency) != (b.currency == currency)) {
            return a.currency == currency ? -1 : 1;
          }
          return a.currency.compareTo(b.currency);
        });

  /// Lo de una categoría en la moneda grande.
  BigInt amount(String id, String kind) =>
      of(
        id,
        kind,
      ).where((row) => row.currency == currency).firstOrNull?.amount ??
      BigInt.zero;
}

/// «1 movimiento», «12 movimientos».
String movementCount(int count) =>
    count == 1 ? '1 movimiento' : '$count movimientos';
