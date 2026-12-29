import 'dart:async';

import 'package:money_manager/features/statistics/statistics_period.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

/// Un movimiento del servidor de mentira: día, tipo, importe y de dónde.
typedef LedgerEntry = ({
  DateTime day,
  String kind,
  int amount,
  String category,
  String account,
  String currency,
});

LedgerEntry spent(
  DateTime day,
  int amount, {
  String category = 'food',
  String account = 'bank',
  String currency = 'HNL',
}) => (
  day: day,
  kind: 'expense',
  amount: amount,
  category: category,
  account: account,
  currency: currency,
);

LedgerEntry earned(
  DateTime day,
  int amount, {
  String category = 'salary',
  String account = 'bank',
  String currency = 'HNL',
}) => (
  day: day,
  kind: 'income',
  amount: amount,
  category: category,
  account: account,
  currency: currency,
);

/// Un servidor de estadísticas con memoria: suma los movimientos que tiene para
/// el rango, la cuenta y el tramo que le piden, igual que el de verdad. Así las
/// pruebas comprueban cifras y no solo qué se pidió.
class LedgerStatistics implements StatisticsRepository {
  LedgerStatistics(this.entries, {this.names = const {}});
  final List<LedgerEntry> entries;
  final Map<String, String> names;

  final requests = <Map<String, String>>[];
  final noteRequests = <Map<String, String>>[];

  /// Las peticiones que fallan y las que esperan a que se complete su puerta.
  bool Function(Map<String, String> filters)? failing;
  Future<void>? Function(Map<String, String> filters)? waiting;

  Map<String, dynamic> report(Map<String, String> f) {
    final from = DateTime.parse(f['from']!), to = DateTime.parse(f['to']!);
    final span = switch (f['granularity']) {
      'week' => StatsSpan.week,
      'month' => StatsSpan.month,
      _ => null,
    };
    final inside = [
      for (final e in entries)
        if (!e.day.isBefore(from) &&
            !e.day.isAfter(to) &&
            (f['accountId'] == null || f['accountId'] == e.account))
          e,
    ];
    Map<String, dynamic> flows(Iterable<LedgerEntry> rows) {
      int sum(String kind) => rows
          .where((e) => e.kind == kind)
          .fold(0, (total, e) => total + e.amount);
      return {
        'income': '${sum('income')}',
        'expense': '${sum('expense')}',
        'net': '${sum('income') - sum('expense')}',
      };
    }

    final currencies = {for (final e in inside) e.currency}.toList()..sort();
    return {
      'timezone': 'America/Tegucigalpa',
      'from': f['from'],
      'to': f['to'],
      'granularity': f['granularity'],
      'totals': [
        for (final currency in currencies)
          {
            'currency': currency,
            ...flows(inside.where((e) => e.currency == currency)),
            'count': inside.where((e) => e.currency == currency).length,
          },
      ],
      'series': [
        for (final currency in currencies)
          for (final day in {
            for (final e in inside)
              if (e.currency == currency)
                span == null ? e.day : periodStart(span, e.day),
          })
            {
              'period': apiDate(day),
              'currency': currency,
              ...flows(
                inside.where(
                  (e) =>
                      e.currency == currency &&
                      (span == null ? e.day : periodStart(span, e.day)) == day,
                ),
              ),
            },
      ],
      'categories': [
        for (final (currency, kind, category) in {
          for (final e in inside) (e.currency, e.kind, e.category),
        })
          {
            'currency': currency,
            'kind': kind,
            'id': category == 'none' ? null : category,
            'name': names[category] ?? category,
            'amount':
                '${inside.where((e) => e.currency == currency && e.kind == kind && e.category == category).fold(0, (sum, e) => sum + e.amount)}',
            'count': 1,
          },
      ],
    };
  }

  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final gate = waiting?.call(filters);
    if (gate != null) await gate;
    if (failing?.call(filters) ?? false) throw Exception('private error');
    return Statistics(report(filters));
  }

  @override
  Future<BalanceSeries> balanceSeries(
    String workspace,
    Map<String, String> filters,
  ) => throw UnimplementedError();

  @override
  Future<CategoryNotes> categoryNotes(
    String workspace,
    Map<String, String> filters,
  ) async {
    noteRequests.add(Map.of(filters));
    return CategoryNotes({
      'items': <Map<String, dynamic>>[],
      'unnamed': {'amount': '0', 'count': 0},
      'rest': {'amount': '0', 'count': 0},
      'total': {'amount': '0', 'count': 0},
    });
  }
}
