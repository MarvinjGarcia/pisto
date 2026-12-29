import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/response_snapshot.dart';
import 'package:money_manager/core/charts/chart_format.dart';
import 'package:money_manager/features/statistics/pace.dart';
import 'package:money_manager/features/statistics/statistics_period.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

import 'statistics_ledger.dart';

void main() {
  Future<Statistics> report(
    List<LedgerEntry> entries,
    StatsRange range,
    String granularity,
  ) => LedgerStatistics(entries).statistics('w', {
    'from': apiDate(range.from),
    'to': apiDate(range.to),
    'granularity': granularity,
  });

  test('accumulates every day, quiet days included', () async {
    final range = StatsRange(DateTime(2026, 10), DateTime(2026, 10, 10));
    final days = accumulatedByDay(
      await report(
        [
          spent(DateTime(2026, 10, 2), 500),
          spent(DateTime(2026, 10, 5), 250),
          spent(DateTime(2026, 10, 5), 1, currency: 'USD'),
          earned(DateTime(2026, 10, 6), 9000),
        ],
        range,
        'day',
      ),
      'HNL',
      range,
      value: (point) => point.expense,
    );
    expect(days, hasLength(10));
    expect(days[0], BigInt.zero);
    expect(days[1], BigInt.from(500));
    expect(days[3], BigInt.from(500));
    expect(days.last, BigInt.from(750));
  });

  test('adds up the months of each year, and empty periods are zero', () async {
    final starts = periodsEndingAt(StatsSpan.year, DateTime(2026), 3);
    final years = amountsByPeriod(
      StatsSpan.year,
      starts,
      (await report(
        [
          spent(DateTime(2024, 2), 100),
          spent(DateTime(2024, 11), 30),
          spent(DateTime(2026, 5), 7),
        ],
        StatsRange(starts.first, DateTime(2026, 12, 31)),
        'month',
      )).seriesFor('HNL'),
      value: (point) => point.expense,
    );
    expect(years, [BigInt.from(130), BigInt.zero, BigInt.from(7)]);
  });

  test('whole percentages always add up to 100', () {
    List<int> of(List<int> values) =>
        wholePercents([for (final value in values) BigInt.from(value)]);
    expect(of([1, 1, 1]), [34, 33, 33]);
    expect(of([580, 240, 181]), [58, 24, 18]);
    expect(of([0, 0]), [0, 0]);
    expect(of([]), isEmpty);
    expect(wholePercents([BigInt.parse('900719925474099101'), BigInt.one]), [
      100,
      0,
    ]);
    expect(formatShare(0, BigInt.one), '<1 %');
    expect(formatShare(0, BigInt.zero), '0 %');
    expect(formatShare(39, BigInt.one), '39 %');
  });

  test(
    'the saved copy keeps the month of Billetera and nothing else',
    () async {
      final snapshot = ResponseSnapshot(MemorySnapshotStorage());
      await snapshot.bind('user');
      String path(String from, String to, String rest) =>
          '/workspaces/w/statistics?from=$from&to=$to&$rest';
      final home = path('2026-12-01', '2026-12-28', 'granularity=month');
      snapshot.keep(home, {'home': true});
      for (final other in [
        path('2026-12-01', '2026-12-28', 'granularity=day'),
        path('2026-11-01', '2026-11-30', 'granularity=day'),
        path('2026-07-01', '2026-12-28', 'granularity=month'),
        path('2026-12-01', '2026-12-28', 'granularity=month&accountId=a'),
      ]) {
        expect(ResponseSnapshot.keeps(other), isFalse, reason: other);
        snapshot.keep(other, {'other': true});
      }
      expect(snapshot.peek(home), {'home': true});
      // La de mañana reemplaza a la de hoy.
      final tomorrow = path('2026-12-01', '2026-12-29', 'granularity=month');
      snapshot.keep(tomorrow, {'home': 2});
      expect(snapshot.peek(home), {'home': 2});
      await Future<void>.delayed(const Duration(milliseconds: 650));
    },
  );
}
