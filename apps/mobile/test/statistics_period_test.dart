import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/statistics/statistics_period.dart';

void main() {
  // Lunes.
  final now = DateTime(2026, 12, 28, 18, 30);
  StatsRange range(DateTime from, DateTime to) => StatsRange(from, to);
  StatsPeriod current(StatsSpan span) => StatsPeriod.current(span);

  group('what a period covers', () {
    test('the current ones end today; weeks start on Monday', () {
      final wednesday = DateTime(2026, 12, 30, 9);
      expect(
        rangeOf(current(StatsSpan.week), wednesday),
        range(DateTime(2026, 12, 28), DateTime(2026, 12, 30)),
      );
      expect(
        rangeOf(current(StatsSpan.week), DateTime(2027, 1, 3, 23)),
        range(DateTime(2026, 12, 28), DateTime(2027, 1, 3)),
        reason: 'el domingo cierra la semana',
      );
      expect(
        rangeOf(current(StatsSpan.month), now),
        range(DateTime(2026, 12), DateTime(2026, 12, 28)),
      );
      expect(
        rangeOf(current(StatsSpan.year), now),
        range(DateTime(2026), DateTime(2026, 12, 28)),
      );
    });

    test('the past ones are whole', () {
      expect(
        rangeOf(StatsPeriod(StatsSpan.month, start: DateTime(2028, 2)), now).to,
        DateTime(2028, 2, 29),
      );
      expect(
        rangeOf(StatsPeriod(StatsSpan.year, start: DateTime(2025)), now).to,
        DateTime(2025, 12, 31),
      );
    });

    test('30 and 90 days end today, and a range is used as given', () {
      expect(rangeOf(current(StatsSpan.days30), now).days, 30);
      expect(rangeOf(current(StatsSpan.days90), now).days, 90);
      final custom = range(DateTime(2025, 5, 3), DateTime(2025, 6, 1));
      expect(rangeOf(StatsPeriod.custom(custom), now), custom);
      expect(apiDate(custom.from), '2025-05-03');
    });

    test('daylight saving never changes the day count', () {
      expect(range(DateTime(2026, 3, 1), DateTime(2026, 3, 31)).days, 31);
      expect(range(DateTime(2026, 11, 1), DateTime(2026, 11, 30)).days, 30);
    });

    test(
      'up to a year goes day by day; the server gives 400 points at most',
      () {
        String of(int days) =>
            range(DateTime(2027), DateTime(2027, 1, days)).granularity;
        expect(of(1), 'day');
        expect(of(366), 'day');
        expect(of(367), 'month');
      },
    );
  });

  group('what it is compared with', () {
    void check(
      StatsPeriod period,
      DateTime now, {
      required StatsRange toDate,
      required StatsRange whole,
      required String phrase,
    }) {
      final comparison = comparisonFor(period, now);
      expect(comparison.toDate, toDate);
      expect(comparison.whole, whole);
      expect(comparison.phrase, phrase);
    }

    test('this month, with the same days of the previous one', () {
      check(
        current(StatsSpan.month),
        now,
        toDate: range(DateTime(2026, 11), DateTime(2026, 11, 28)),
        whole: range(DateTime(2026, 11), DateTime(2026, 11, 30)),
        phrase: 'al 28 de noviembre',
      );
      check(
        current(StatsSpan.month),
        DateTime(2027, 1, 5),
        toDate: range(DateTime(2026, 12), DateTime(2026, 12, 5)),
        whole: range(DateTime(2026, 12), DateTime(2026, 12, 31)),
        phrase: 'al 5 de diciembre de 2026',
      );
    });

    test('a whole month, with the whole previous one', () {
      final november = range(DateTime(2026, 11), DateTime(2026, 11, 30));
      final october = range(DateTime(2026, 10), DateTime(2026, 10, 31));
      check(
        StatsPeriod(StatsSpan.month, start: november.from),
        now,
        toDate: october,
        whole: october,
        phrase: 'en octubre',
      );
      // El último día de febrero el mes ya está entero.
      final january = range(DateTime(2027), DateTime(2027, 1, 31));
      check(
        current(StatsSpan.month),
        DateTime(2027, 2, 28),
        toDate: january,
        whole: january,
        phrase: 'en enero',
      );
    });

    test('a day the previous month does not have stops at its last one', () {
      final february = range(DateTime(2027, 2), DateTime(2027, 2, 28));
      check(
        current(StatsSpan.month),
        DateTime(2027, 3, 30),
        toDate: february,
        whole: february,
        phrase: 'en febrero',
      );
    });

    test('the year, with the same day of the previous year', () {
      check(
        current(StatsSpan.year),
        now,
        toDate: range(DateTime(2025), DateTime(2025, 12, 28)),
        whole: range(DateTime(2025), DateTime(2025, 12, 31)),
        phrase: 'al 28 de diciembre de 2025',
      );
      expect(
        comparisonFor(current(StatsSpan.year), DateTime(2028, 2, 29)).toDate.to,
        DateTime(2027, 2, 28),
      );
      expect(
        comparisonFor(
          StatsPeriod(StatsSpan.year, start: DateTime(2025)),
          now,
        ).phrase,
        'en 2024',
      );
    });

    test('the week, with the same weekdays', () {
      final last = range(DateTime(2026, 12, 21), DateTime(2026, 12, 27));
      check(
        current(StatsSpan.week),
        DateTime(2026, 12, 30),
        toDate: range(last.from, DateTime(2026, 12, 23)),
        whole: last,
        phrase: 'la semana pasada a estas alturas',
      );
      check(
        StatsPeriod(StatsSpan.week, start: last.from),
        now,
        toDate: range(DateTime(2026, 12, 14), DateTime(2026, 12, 20)),
        whole: range(DateTime(2026, 12, 14), DateTime(2026, 12, 20)),
        phrase: 'la semana anterior',
      );
    });

    test('any other range, with as many days right before', () {
      final before = range(DateTime(2026, 10, 30), DateTime(2026, 11, 28));
      check(
        current(StatsSpan.days30),
        now,
        toDate: before,
        whole: before,
        phrase: 'en los 30 días anteriores',
      );
    });

    test('the chart is as long as the longest of the two', () {
      int length(int month) => comparisonFor(
        StatsPeriod(StatsSpan.month, start: DateTime(2026, month)),
        now,
      ).length;
      expect(length(11), 31, reason: 'noviembre contra octubre');
      expect(length(3), 31, reason: 'marzo contra febrero');
    });
  });

  group('which bars are shown', () {
    DateTime end(DateTime start, {DateTime? from}) => barsEndFor(
      StatsSpan.month,
      start: start,
      current: DateTime(2026, 12),
      end: from,
    );

    test('the latest ones while the month is among them', () {
      expect(end(DateTime(2026, 12)), DateTime(2026, 12));
      expect(
        end(DateTime(2026, 7), from: DateTime(2026, 12)),
        DateTime(2026, 12),
      );
    });

    test('past either end they move to keep months on both sides', () {
      expect(
        end(DateTime(2026, 6), from: DateTime(2026, 12)),
        DateTime(2026, 7),
      );
      expect(
        end(DateTime(2026, 8), from: DateTime(2026, 7)),
        DateTime(2026, 12),
      );
      expect(end(DateTime(2024, 1)), DateTime(2024, 2));
    });

    test('each one starts where its period starts', () {
      expect(periodsEndingAt(StatsSpan.month, DateTime(2027, 2), 4), [
        DateTime(2026, 11),
        DateTime(2026, 12),
        DateTime(2027),
        DateTime(2027, 2),
      ]);
      expect(periodsEndingAt(StatsSpan.week, DateTime(2027, 1, 4), 2), [
        DateTime(2026, 12, 28),
        DateTime(2027, 1, 4),
      ]);
    });
  });

  test('names are in Spanish and as short as they can be', () {
    String name(StatsSpan span, [DateTime? start]) =>
        periodLabel(StatsPeriod(span, start: start), now);
    expect(name(StatsSpan.month), 'Diciembre');
    expect(name(StatsSpan.month, DateTime(2025, 11)), 'Noviembre 2025');
    expect(name(StatsSpan.year), '2026');
    expect(name(StatsSpan.days90), '90 días');
    expect(name(StatsSpan.week, DateTime(2026, 12, 21)), '21–27 dic');
    expect(name(StatsSpan.week), '28 dic – 3 ene');
    expect(name(StatsSpan.week, DateTime(2025, 12, 22)), '22–28 dic 2025');
    expect(barLabel(StatsSpan.week, DateTime(2026, 12, 21)), '21 dic');
    expect(barLabel(StatsSpan.year, DateTime(2025)), '2025');
  });
}
