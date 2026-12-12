import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/accounts/account_detail_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'home_test.dart' show HomeFinance, account, owner;
import 'movements_test.dart' show FakeMovements;

void main() {
  late FakeMovements movements;
  late PrivacyController privacy;
  final registered = <String>[], opened = <String>[];

  setUp(() {
    movements = FakeMovements();
    privacy = PrivacyController(MemoryUsageStore());
    registered.clear();
    opened.clear();
  });

  Future<void> render(
    WidgetTester tester, {
    Workspace workspace = owner,
    Account? shown,
  }) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            PrivacyScope(controller: privacy, child: child!),
        home: Scaffold(
          body: AccountDetailScreen(
            workspace: workspace,
            finance: HomeFinance(),
            account: shown ?? account('bank', 'Banco', 'HNL', 250000),
            movements: movements,
            onRegister: (account) async => registered.add(account.id),
            onOpenMovements: (account) => opened.add(account.id),
            clock: () => DateTime(2026, 10, 10, 15),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the card, its share, the month and its movements', (
    tester,
  ) async {
    await render(tester);
    expect(find.text('Banco'), findsWidgets);
    // 2,500 de 2,600 lempiras que suman al total (lo apartado no cuenta).
    expect(find.text('96 % de tu dinero'), findsOneWidget);
    expect(find.text('Salió en oct.'), findsOneWidget);
    expect(find.text('−L 12.50'), findsWidgets);
    expect(find.text('Almuerzo'), findsOneWidget);
    // Pide solo los de esta cuenta, y los del mes desde el día 1.
    expect(movements.filters, everyElement(containsPair('accountId', 'bank')));
    expect(
      movements.filters.map((f) => f['from']),
      contains(DateTime(2026, 10).toUtc().toIso8601String()),
    );
  });

  testWidgets('registers with this account and refreshes afterwards', (
    tester,
  ) async {
    await render(tester);
    final before = movements.filters.length;
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(registered, ['bank']);
    expect(movements.filters.length, greaterThan(before));
    await tester.tap(find.text('Movimientos').first);
    expect(opened, ['bank']);
  });

  testWidgets('a reader only sees the movements, not the write actions', (
    tester,
  ) async {
    await render(
      tester,
      workspace: const Workspace(
        id: 'one',
        name: 'Personal',
        currency: 'HNL',
        role: 'viewer',
      ),
    );
    expect(find.text('Registrar'), findsNothing);
    expect(find.text('Editar'), findsNothing);
  });

  testWidgets('an account outside the total says so and shows no share', (
    tester,
  ) async {
    await render(
      tester,
      shown: account('apart', 'Ahorro aparte', 'HNL', 99900, included: false),
    );
    expect(find.text('Fuera del saldo total'), findsOneWidget);
    expect(find.textContaining('de tu dinero'), findsNothing);
  });

  testWidgets('hidden totals hide the share too', (tester) async {
    privacy.setHideTotals(true);
    await render(tester);
    expect(find.textContaining('de tu dinero'), findsNothing);
  });
}
