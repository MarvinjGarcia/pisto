import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/home/month_pace.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

/// Una respuesta de la API con el gasto de cada día: `{(año, mes, día): centavos}`.
Statistics _stats(
  Map<(int, int, int), int> expenses, {
  String currency = 'HNL',
  int income = 0,
  int? totalExpense,
  bool withTotals = true,
}) {
  String two(int value) => value.toString().padLeft(2, '0');
  final spent = totalExpense ?? expenses.values.fold<int>(0, (a, b) => a + b);
  return Statistics({
    'timezone': 'America/Tegucigalpa',
    'from': '2026-01-01',
    'to': '2026-12-31',
    'granularity': 'day',
    'totals': withTotals
        ? [
            {
              'currency': currency,
              'income': '$income',
              'expense': '$spent',
              'net': '${income - spent}',
              'count': expenses.length,
            },
          ]
        : [],
    'series': [
      for (final entry in expenses.entries)
        {
          'period':
              '${entry.key.$1}-${two(entry.key.$2)}-${two(entry.key.$3)}',
          'currency': currency,
          'income': '0',
          'expense': '${entry.value}',
          'net': '-${entry.value}',
        },
    ],
    'categories': [],
  });
}

void main() {
  final today = DateTime(2026, 10, 10);

  group('MonthPace', () {
    test('accumulates the spending of every day, quiet days included', () {
      final pace = MonthPace.from(
        today: today,
        currency: 'HNL',
        month: _stats({(2026, 10, 2): 500, (2026, 10, 5): 250}),
      );
      expect(pace.current, hasLength(10));
      expect(pace.current[0], BigInt.zero);
      expect(pace.current[1], BigInt.from(500));
      expect(pace.current[3], BigInt.from(500));
      expect(pace.current[4], BigInt.from(750));
      expect(pace.current.last, BigInt.from(750));
      expect(pace.spent, BigInt.from(750));
      expect(pace.days, 31);
    });

    test('compares with the same day of the previous month', () {
      final pace = MonthPace.from(
        today: today,
        currency: 'HNL',
        month: _stats({(2026, 10, 3): 800}),
        previousMonth: _stats({
          (2026, 9, 3): 600,
          (2026, 9, 10): 400,
          (2026, 9, 11): 9000,
        }),
      );
      // El 11 de septiembre ya no cuenta «a esta altura».
      expect(pace.previousToDate, BigInt.from(1000));
      expect(pace.difference, BigInt.from(-200));
      expect(pace.previous, hasLength(30));
      expect(pace.previous!.last, BigInt.from(10000));
    });

    test('a shorter previous month is compared in full', () {
      final pace = MonthPace.from(
        today: DateTime(2026, 3, 31),
        currency: 'HNL',
        month: _stats({(2026, 3, 5): 1000}),
        previousMonth: _stats({(2026, 2, 10): 700, (2026, 2, 28): 100}),
      );
      expect(pace.previous, hasLength(28));
      expect(pace.previousToDate, BigInt.from(800));
      expect(pace.difference, BigInt.from(200));
    });

    test('in January the previous month is December of the last year', () {
      final pace = MonthPace.from(
        today: DateTime(2026, 1, 15),
        currency: 'HNL',
        month: _stats({(2026, 1, 2): 300}),
        previousMonth: _stats({(2025, 12, 2): 100}),
      );
      expect(pace.previousStart, DateTime(2025, 12));
      expect(pace.previousToDate, BigInt.from(100));
      expect(pace.difference, BigInt.from(200));
    });

    test('a previous month without spending has nothing to compare', () {
      final pace = MonthPace.from(
        today: today,
        currency: 'HNL',
        month: _stats({(2026, 10, 3): 800}),
        previousMonth: _stats({}),
      );
      expect(pace.previous, isNull);
      expect(pace.previousToDate, isNull);
      expect(pace.difference, isNull);
      expect(pace.hasSpending, isTrue);
    });

    test('a previous month that failed to load is not compared either', () {
      final pace = MonthPace.from(
        today: today,
        currency: 'HNL',
        month: _stats({(2026, 10, 3): 800}),
      );
      expect(pace.previous, isNull);
      expect(pace.difference, isNull);
    });

    test('only the chosen currency and the right month count', () {
      final usd = _stats({(2026, 10, 2): 999}, currency: 'USD');
      final pace = MonthPace.from(
        today: today,
        currency: 'HNL',
        month: _stats({
          (2026, 10, 2): 100,
          // Un punto de otro mes no entra, aunque la API lo enviara.
          (2026, 9, 2): 50,
        }),
        previousMonth: usd,
      );
      expect(pace.spent, BigInt.from(100));
      expect(pace.previous, isNull, reason: 'el mes anterior solo tiene USD');
      expect(
        MonthPace.from(today: today, currency: 'USD', month: usd).spent,
        BigInt.from(999),
      );
    });

    test('totals come from the report and default to zero', () {
      final pace = MonthPace.from(
        today: today,
        currency: 'HNL',
        month: _stats({(2026, 10, 2): 300}, income: 2800),
      );
      expect(pace.income, BigInt.from(2800));
      expect(pace.expense, BigInt.from(300));
      expect(pace.net, BigInt.from(2500));
      final quiet = MonthPace.from(
        today: today,
        currency: 'HNL',
        month: _stats({}, withTotals: false),
      );
      expect(quiet.income, BigInt.zero);
      expect(quiet.net, BigInt.zero);
      expect(quiet.hasSpending, isFalse);
    });

    test('the first day of the month already has a point', () {
      final pace = MonthPace.from(
        today: DateTime(2026, 10, 1),
        currency: 'HNL',
        month: _stats({(2026, 10, 1): 120}),
        previousMonth: _stats({(2026, 9, 1): 80, (2026, 9, 20): 500}),
      );
      expect(pace.current, [BigInt.from(120)]);
      expect(pace.previousToDate, BigInt.from(80));
      expect(pace.difference, BigInt.from(40));
    });
  });
}
