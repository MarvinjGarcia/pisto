import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/statistics/statistics_period.dart';

void main() {
  final now = DateTime(2026, 10, 10, 18, 30);

  test('quick periods end today (or at the end of last month) and count days inclusively', () {
    StatsRange of(StatsPeriod period) => rangeFor(period, now);
    expect(of(StatsPeriod.days7).from, DateTime(2026, 10, 4));
    expect(of(StatsPeriod.days7).days, 7);
    expect(of(StatsPeriod.days30).from, DateTime(2026, 9, 11));
    expect(of(StatsPeriod.days30).days, 30);
    expect(of(StatsPeriod.days90).from, DateTime(2026, 7, 13));
    expect(of(StatsPeriod.days90).days, 90);
    expect(of(StatsPeriod.thisMonth).from, DateTime(2026, 10));
    expect(of(StatsPeriod.thisMonth).to, DateTime(2026, 10, 10));
    expect(of(StatsPeriod.lastMonth).from, DateTime(2026, 9));
    expect(of(StatsPeriod.lastMonth).to, DateTime(2026, 9, 30));
    expect(of(StatsPeriod.thisYear).from, DateTime(2026));
  });

  test('last month works across a year boundary and in leap years', () {
    final january = rangeFor(StatsPeriod.lastMonth, DateTime(2027, 1, 5));
    expect(january.from, DateTime(2026, 12));
    expect(january.to, DateTime(2026, 12, 31));
    final march = rangeFor(StatsPeriod.lastMonth, DateTime(2028, 3, 2));
    expect(march.to, DateTime(2028, 2, 29));
    expect(march.days, 29);
  });

  test('daylight saving never changes the day count', () {
    // 2026-03-08 es el cambio de hora en EE. UU.; el recuento usa fechas civiles.
    expect(StatsRange(DateTime(2026, 3, 1), DateTime(2026, 3, 31)).days, 31);
    expect(StatsRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30)).days, 30);
  });

  test('granularity keeps the chart at about 31 bars at most', () {
    String of(int days) => StatsRange(
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 1).add(Duration(days: days - 1)),
    ).granularity;
    expect(of(1), 'day');
    expect(of(31), 'day');
    expect(of(32), 'week');
    expect(of(120), 'week');
    expect(of(121), 'month');
    expect(of(1000), 'month');
  });

  test('a custom range is used as given', () {
    final custom = StatsRange(DateTime(2025, 5, 3), DateTime(2025, 6, 1));
    final range = rangeFor(StatsPeriod.custom, now, custom: custom);
    expect(range.from, DateTime(2025, 5, 3));
    expect(range.to, DateTime(2025, 6, 1));
    expect(apiDate(range.from), '2025-05-03');
  });

  test('labels are Spanish and name the bucket', () {
    final friday = DateTime(2026, 10, 9);
    expect(axisLabel(friday, 'day'), '9');
    expect(axisLabel(friday, 'week'), '9 oct');
    expect(axisLabel(friday, 'month'), 'oct');
    expect(
      periodCaption(DateTime(2026, 10, 5), 'week'),
      startsWith('Semana del'),
    );
    expect(periodName(StatsPeriod.thisMonth), 'Este mes');
  });
}
