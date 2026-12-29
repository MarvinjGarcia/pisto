import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/charts/chart_format.dart';

void main() {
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
}
