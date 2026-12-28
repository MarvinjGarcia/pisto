import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/format.dart';

void main() {
  final now = DateTime(2026, 10, 9);

  test('formatDay omits the year only for the current year', () {
    expect(formatDay(DateTime(2026, 5, 1), now: now), '1 may');
    expect(formatDay(DateTime(2025, 12, 31), now: now), '31 dic 2025');
  });

  test('formatCount separates the thousands like the amounts do', () {
    expect(
      [
        for (final n in [0, 63, 999, 1324, 1234567]) formatCount(n),
      ],
      ['0', '63', '999', '1,324', '1,234,567'],
    );
  });

  test('formatDateTime shows a readable Spanish date and 12-hour time', () {
    final text = formatDateTime(DateTime(2026, 10, 9, 17, 5));
    expect(text, startsWith('9 oct 2026, 5:05'));
    expect(text, isNot(contains('2026-10-09')));
  });

  test('formatMonth turns a YYYY-MM month into a short Spanish month', () {
    expect(formatMonth('2026-05'), 'may 2026');
    expect(formatMonth('2026-12'), 'dic 2026');
  });

  test('formatApiDay formats YYYY-MM-DD and keeps unknown input untouched', () {
    expect(formatApiDay('2025-05-01'), '1 may 2025');
    expect(formatApiDay('no-es-fecha'), 'no-es-fecha');
    expect(formatMonth('desconocido'), 'desconocido');
  });
}
