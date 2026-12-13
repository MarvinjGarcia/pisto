import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/statistics/account_split.dart';

import 'home_test.dart' show account;
import 'movements_test.dart' show FakeMovements;

/// Responde el gasto de cada cuenta según su id.
class SplitMovements extends FakeMovements {
  SplitMovements(this.spent);
  final Map<String, int> spent;
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    final minor = spent[query['accountId']] ?? 0;
    return MovementPage({
      'items': [],
      'total': 0,
      'summary': [
        {'currency': 'HNL', 'income_minor': '0', 'expense_minor': '$minor'},
      ],
    });
  }
}

void main() {
  final accounts = [
    account('cash', 'Efectivo', 'HNL', 1000),
    account('bank', 'Atlántida', 'HNL', 1000),
    account('visa', 'Visa', 'HNL', 1000),
    account('usd', 'Dólares', 'USD', 1000),
  ];

  Future<List<String>> render(
    WidgetTester tester,
    SplitMovements movements,
  ) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSplit(
            repository: movements,
            workspace: 'ws',
            accounts: accounts,
            currency: 'HNL',
            kind: 'expense',
            from: DateTime(2026, 12),
            to: DateTime(2026, 12, 31),
            onOpen: (account) => opened.add(account.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return opened;
  }

  testWidgets('splits the spending by account, largest first, adding to 100', (
    tester,
  ) async {
    final movements = SplitMovements({'bank': 580, 'visa': 240, 'cash': 181});
    final opened = await render(tester, movements);
    expect(find.text('De qué tarjeta salió'), findsOneWidget);
    expect(find.text('Atlántida 58 %'), findsOneWidget);
    expect(find.text('Visa 24 %'), findsOneWidget);
    expect(find.text('Efectivo 18 %'), findsOneWidget);
    double left(String text) => tester.getTopLeft(find.text(text)).dx;
    expect(left('Atlántida 58 %'), lessThan(left('Visa 24 %')));
    // Solo las cuentas de la moneda, con su id, el tipo y el período (el último
    // día entero incluido).
    expect(movements.filters.map((f) => f['accountId']).toSet(), {
      'cash',
      'bank',
      'visa',
    });
    expect(movements.filters.first['kind'], 'expense');
    expect(
      movements.filters.first['to'],
      DateTime(2027).toUtc().toIso8601String(),
    );
    await tester.tap(find.text('Visa 24 %'));
    expect(opened, ['visa']);
  });

  testWidgets('with spending in a single account there is nothing to split', (
    tester,
  ) async {
    await render(tester, SplitMovements({'bank': 580}));
    expect(find.text('De qué tarjeta salió'), findsNothing);
  });
}
