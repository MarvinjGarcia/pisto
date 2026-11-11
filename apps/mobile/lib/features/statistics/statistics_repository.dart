import '../../core/api/api_client.dart';

/// Fecha civil `YYYY-MM-DD` de la API como fecha local sin hora.
DateTime parseApiDay(String day) {
  final parts = day.split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

BigInt _big(Object? value) => BigInt.parse(value.toString());

/// Ingresos y gastos reales de una moneda en un periodo.
class CurrencyTotals {
  CurrencyTotals(Map<String, dynamic> data)
    : currency = data['currency'] as String,
      income = _big(data['income']),
      expense = _big(data['expense']),
      net = _big(data['net']),
      count = data['count'] as int;
  final String currency;
  final BigInt income, expense, net;
  final int count;
}

/// Ingresos y gastos de una moneda en un tramo (día, semana o mes).
class SeriesPoint {
  SeriesPoint(Map<String, dynamic> data)
    : period = parseApiDay(data['period'] as String),
      currency = data['currency'] as String,
      income = _big(data['income']),
      expense = _big(data['expense']),
      net = _big(data['net']);
  final DateTime period;
  final String currency;
  final BigInt income, expense, net;
}

class CategoryTotal {
  CategoryTotal(Map<String, dynamic> data)
    : currency = data['currency'] as String,
      kind = data['kind'] as String,
      id = data['id'] as String?,
      name = data['name'] as String,
      amount = _big(data['amount']),
      count = data['count'] as int;
  final String currency, kind, name;
  final String? id;
  final BigInt amount;
  final int count;
}

/// Lo gastado (o ingresado) con una misma nota, p. ej. «Netflix». La nota es
/// `null` en los renglones que juntan varias («sin detalle», «otros»).
class NoteTotal {
  NoteTotal(Map<String, dynamic> data)
    : note = data['note'] as String?,
      amount = _big(data['amount']),
      count = data['count'] as int;
  final String? note;
  final BigInt amount;
  final int count;
}

/// Cómo se reparte una categoría entre las notas con que se anotó: las de mayor
/// importe con nombre, lo que no cabe en esa lista (`rest`) y lo que no tiene un
/// detalle que se repita, es decir, notas vacías o frases largas (`unnamed`).
class CategoryNotes {
  CategoryNotes(Map<String, dynamic> data)
    : items = (data['items'] as List)
          .map((item) => NoteTotal(item as Map<String, dynamic>))
          .toList(),
      unnamed = NoteTotal(data['unnamed'] as Map<String, dynamic>),
      rest = NoteTotal(data['rest'] as Map<String, dynamic>),
      total = NoteTotal(data['total'] as Map<String, dynamic>);
  final List<NoteTotal> items;
  final NoteTotal unnamed, rest, total;

  /// Hay al menos una nota con nombre que mostrar.
  bool get hasDetail => items.isNotEmpty || rest.count > 0;
}

/// Periodo de igual duración inmediatamente anterior, para comparar.
class PreviousPeriod {
  PreviousPeriod(Map<String, dynamic> data)
    : from = data['from'] as String,
      to = data['to'] as String,
      totals = (data['totals'] as List)
          .map((item) => CurrencyTotals(item as Map<String, dynamic>))
          .toList(),
      categories = (data['categories'] as List)
          .map((item) => CategoryTotal(item as Map<String, dynamic>))
          .toList();
  final String from, to;
  final List<CurrencyTotals> totals;
  final List<CategoryTotal> categories;
  CurrencyTotals? totalsFor(String currency) =>
      totals.where((total) => total.currency == currency).firstOrNull;
}

class Statistics {
  Statistics(Map<String, dynamic> data)
    : timezone = data['timezone'] as String,
      from = data['from'] as String,
      to = data['to'] as String,
      granularity = data['granularity'] as String? ?? 'month',
      totals = (data['totals'] as List)
          .map((item) => CurrencyTotals(item as Map<String, dynamic>))
          .toList(),
      // Una API anterior a las series solo enviaba `monthly`: se usa igual.
      series = ((data['series'] ?? data['monthly']) as List).map((item) {
        final row = Map<String, dynamic>.of(item as Map<String, dynamic>);
        row['period'] ??= '${row['month']}-01';
        return SeriesPoint(row);
      }).toList(),
      categories = (data['categories'] as List)
          .map((item) => CategoryTotal(item as Map<String, dynamic>))
          .toList(),
      previous = data['previous'] == null
          ? null
          : PreviousPeriod(data['previous'] as Map<String, dynamic>);
  final String timezone, from, to, granularity;
  final List<CurrencyTotals> totals;
  final List<SeriesPoint> series;
  final List<CategoryTotal> categories;
  final PreviousPeriod? previous;

  CurrencyTotals? totalsFor(String currency) =>
      totals.where((total) => total.currency == currency).firstOrNull;
  List<SeriesPoint> seriesFor(String currency) =>
      series.where((point) => point.currency == currency).toList();

  /// Categorías de una moneda y tipo, de mayor a menor importe.
  List<CategoryTotal> categoriesFor(String currency, String kind) =>
      categories
          .where((row) => row.currency == currency && row.kind == kind)
          .toList()
        ..sort((a, b) {
          final order = b.amount.compareTo(a.amount);
          return order != 0 ? order : a.name.compareTo(b.name);
        });
}

class BalancePoint {
  BalancePoint(Map<String, dynamic> data)
    : period = parseApiDay(data['period'] as String),
      end = parseApiDay(data['end'] as String),
      balance = _big(data['balance']);
  final DateTime period, end;
  final BigInt balance;
}

/// Saldo al cierre de cada tramo y el saldo con que empezó el rango.
class CurrencyBalance {
  CurrencyBalance(Map<String, dynamic> data)
    : currency = data['currency'] as String,
      start = _big(data['start']),
      points = (data['points'] as List)
          .map((item) => BalancePoint(item as Map<String, dynamic>))
          .toList();
  final String currency;
  final BigInt start;
  final List<BalancePoint> points;
  BigInt get last => points.isEmpty ? start : points.last.balance;
}

class BalanceSeries {
  BalanceSeries(Map<String, dynamic> data)
    : series = (data['series'] as List)
          .map((item) => CurrencyBalance(item as Map<String, dynamic>))
          .toList();
  final List<CurrencyBalance> series;
  CurrencyBalance? of(String currency) =>
      series.where((item) => item.currency == currency).firstOrNull;
}

// Solo la proporción gráfica acotada pasa a double; los importes nunca.
double chartRatio(String amount, BigInt maximum) {
  if (maximum <= BigInt.zero) return 0;
  final scaled = BigInt.parse(amount) * BigInt.from(10000) ~/ maximum;
  if (scaled < BigInt.zero) return 0;
  if (scaled > BigInt.from(10000)) return 1;
  return scaled.toDouble() / 10000;
}

abstract interface class StatisticsRepository {
  Future<Statistics> statistics(String workspace, Map<String, String> filters);
  Future<BalanceSeries> balanceSeries(
    String workspace,
    Map<String, String> filters,
  );

  /// El reparto por nota de una categoría. Filtros: `from`, `to`, `kind`,
  /// `categoryId` y `currency` (los cinco obligatorios) y, opcional, `accountId`.
  Future<CategoryNotes> categoryNotes(
    String workspace,
    Map<String, String> filters,
  );
}

class ApiStatisticsRepository implements StatisticsRepository {
  ApiStatisticsRepository(this.api);
  final ApiClient api;
  String _path(String workspace, String module, Map<String, String> filters) =>
      '/workspaces/${Uri.encodeComponent(workspace)}/$module?${Uri(queryParameters: filters).query}';
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async => Statistics(
    await api.get(_path(workspace, 'statistics', filters))
        as Map<String, dynamic>,
  );
  @override
  Future<BalanceSeries> balanceSeries(
    String workspace,
    Map<String, String> filters,
  ) async => BalanceSeries(
    await api.get(_path(workspace, 'balance-series', filters))
        as Map<String, dynamic>,
  );
  @override
  Future<CategoryNotes> categoryNotes(
    String workspace,
    Map<String, String> filters,
  ) async => CategoryNotes(
    await api.get(_path(workspace, 'statistics/category-notes', filters))
        as Map<String, dynamic>,
  );
}
