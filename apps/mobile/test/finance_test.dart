import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

void main() {
  test(
    'exact totals separate currencies and preserve archived included balances',
    () {
      Account account(
        String id,
        String currency,
        String balance, {
        bool archived = false,
        bool included = true,
      }) => Account(
        id: id,
        name: id,
        currency: currency,
        balance: BigInt.parse(balance),
        included: included,
        archived: archived,
      );
      final totals = accountTotals([
        account('a', 'HNL', '9007199254740991'),
        account('b', 'HNL', '9007199254740991', archived: true),
        account('c', 'HNL', '500', included: false),
        account('d', 'USD', '-105'),
      ]);
      expect(totals['HNL'], BigInt.parse('18014398509481982'));
      expect(formatMoney(totals['HNL']!, 'HNL'), '180,143,985,094,819.82 HNL');
      expect(formatMoney(totals['USD']!, 'USD'), '-1.05 USD');
      expect(formatMoney(BigInt.zero, 'EUR'), '0.00 EUR');
    },
  );
}
