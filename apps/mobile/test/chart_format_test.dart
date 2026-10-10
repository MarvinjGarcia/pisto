import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/charts/chart_format.dart';

void main() {
  test('compact axis labels read like a person would say them', () {
    expect(compactAmount(0), '0');
    expect(compactAmount(950), '950');
    expect(compactAmount(1500), '1.5 mil');
    expect(compactAmount(2000), '2 mil');
    expect(compactAmount(12000), '12 mil');
    expect(compactAmount(1200000), '1.2 M');
    expect(compactAmount(-2500), '−2.5 mil');
  });

  test('percentages are exact integer arithmetic rounded to a tenth', () {
    expect(formatPercent(BigInt.from(1), BigInt.from(3)), '33.3 %');
    expect(formatPercent(BigInt.from(2), BigInt.from(3)), '66.7 %');
    expect(formatPercent(BigInt.from(1), BigInt.one), '100.0 %');
    expect(formatPercent(BigInt.zero, BigInt.from(5)), '0.0 %');
    expect(formatPercent(BigInt.one, BigInt.zero), '0.0 %');
    // Por encima de 2^53 un double ya perdería el último dígito.
    expect(
      formatPercent(
        BigInt.parse('900719925474099101'),
        BigInt.parse('1801439850948198202'),
      ),
      '50.0 %',
    );
  });

  test(
    'variation is relative to the previous amount and null without a base',
    () {
      expect(variationPercent(BigInt.from(1250), BigInt.from(1000)), 25.0);
      expect(variationPercent(BigInt.from(750), BigInt.from(1000)), -25.0);
      expect(variationPercent(BigInt.from(1000), BigInt.from(1000)), 0.0);
      expect(variationPercent(BigInt.from(5), BigInt.zero), isNull);
      expect(variationPercent(BigInt.zero, BigInt.from(3)), -100.0);
      expect(variationPercent(BigInt.from(4), BigInt.from(3)), 33.3);
      expect(formatVariation(-12.34), '12.3 %');
    },
  );

  test('chart axes use round steps and leave headroom above the data', () {
    final small = niceAxis(0);
    expect((small.interval, small.top), (1.0, 1.0));
    final a = niceAxis(2300);
    expect(a.interval, 1000);
    expect(a.top, 3000);
    final b = niceAxis(28000);
    expect(b.interval, 10000);
    expect(b.top, 30000);
    // Un máximo exacto no pega la barra al borde superior.
    final c = niceAxis(30000);
    expect(c.top, greaterThan(30000));
    final d = niceAxis(0.8);
    expect(d.interval, closeTo(0.5, 1e-9));
    expect(d.top, greaterThan(0.8));
  });
}
