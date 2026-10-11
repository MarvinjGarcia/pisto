import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/movements/movement_groups.dart';
import 'package:money_manager/features/movements/movement_repository.dart';

Movement movement(
  String id,
  DateTime when, {
  String kind = 'expense',
  String amount = '-1000',
  String currency = 'HNL',
  bool cancelled = false,
}) => Movement({
  'id': id,
  'kind': kind,
  'category_id': null,
  'category_name': null,
  'occurred_at': when.toUtc().toIso8601String(),
  'note': '',
  'deleted_at': cancelled ? when.toUtc().toIso8601String() : null,
  'entries': [
    {
      'account_id': 'a',
      'account_name': 'Efectivo',
      'currency': currency,
      'amount_minor': amount,
    },
  ],
});

void main() {
  final now = DateTime(2026, 10, 9, 12);

  test('movements of the same local day share a group, in received order', () {
    final groups = groupByDay([
      movement('1', DateTime(2026, 10, 9, 17)),
      movement('2', DateTime(2026, 10, 9, 8)),
      movement('3', DateTime(2026, 10, 8, 20)),
    ]);
    expect(groups.length, 2);
    expect(groups.first.items.map((m) => m.id), ['1', '2']);
    expect(groups.last.day, DateTime(2026, 10, 8));
  });

  test(
    'the daily net counts only active income and expenses, per currency',
    () {
      final day = DateTime(2026, 10, 9, 10);
      final group = groupByDay([
        movement('1', day, amount: '-38600'),
        movement('2', day, kind: 'income', amount: '10000'),
        movement('3', day, amount: '-500', currency: 'USD'),
        movement('4', day, kind: 'transfer', amount: '-99999'),
        movement('5', day, kind: 'opening_balance', amount: '77777'),
        movement('6', day, amount: '-12345', cancelled: true),
      ]).single;
      expect(group.net, {'HNL': BigInt.from(-28600), 'USD': BigInt.from(-500)});
    },
  );

  test(
    'day labels say today and yesterday and add the year only when needed',
    () {
      expect(dayLabel(DateTime(2026, 10, 9), now: now), 'Hoy · vie 9 oct');
      expect(dayLabel(DateTime(2026, 10, 8), now: now), 'Ayer · jue 8 oct');
      expect(dayLabel(DateTime(2026, 10, 7), now: now), 'mié 7 oct');
      expect(dayLabel(DateTime(2025, 10, 6), now: now), 'lun 6 oct 2025');
    },
  );
}
