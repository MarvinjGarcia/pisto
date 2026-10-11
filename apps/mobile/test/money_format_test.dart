import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/money_format.dart';

void main() {
  test('formatAmount shows the currency symbol and exact cents', () {
    expect(formatAmount(BigInt.from(38600), 'HNL'), 'L 386.00');
    expect(formatAmount(BigInt.from(2800000), 'HNL'), 'L 28,000.00');
    expect(formatAmount(BigInt.from(1250), 'USD'), r'$12.50');
    expect(formatAmount(BigInt.from(5), 'EUR'), '€0.05');
    expect(formatAmount(BigInt.from(100), 'GTQ'), 'GTQ 1.00');
  });

  test(
    'formatAmount marks negatives always and positives only when signed',
    () {
      expect(formatAmount(BigInt.from(-38600), 'HNL'), '−L 386.00');
      expect(formatAmount(BigInt.from(38600), 'HNL'), 'L 386.00');
      expect(
        formatAmount(BigInt.from(38600), 'HNL', signed: true),
        '+L 386.00',
      );
      expect(formatAmount(BigInt.zero, 'HNL', signed: true), 'L 0.00');
    },
  );

  test('formatAmount never loses precision on very large amounts', () {
    final big = BigInt.parse('9007199254740991');
    expect(formatAmount(big, 'HNL'), 'L 90,071,992,547,409.91');
  });

  test(
    'formatTypedAmount groups thousands while the amount is being typed',
    () {
      expect(formatTypedAmount(''), '0');
      expect(formatTypedAmount('5'), '5');
      expect(formatTypedAmount('1250'), '1,250');
      expect(formatTypedAmount('1250.'), '1,250.');
      expect(formatTypedAmount('1250.5'), '1,250.5');
      expect(formatTypedAmount('0.'), '0.');
    },
  );
}
