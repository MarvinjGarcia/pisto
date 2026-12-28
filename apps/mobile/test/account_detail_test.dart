import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/accounts/account_front_card.dart';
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
    bool analysis = false,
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
            onTransfer: (account) async =>
                registered.add('transfer:${account.id}'),
            onOpenMovements: (account) => opened.add(account.id),
            onAnalyze: analysis
                ? (account) => opened.add('stats:${account.id}')
                : null,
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
    // La tarjeta es la misma que en Inicio; bajo el saldo, la parte del total:
    // 2,500 de 2,600 lempiras que suman al total (lo apartado no cuenta).
    expect(
      find.descendant(
        of: find.byType(AccountFrontCard),
        matching: find.text('96 % de todo tu dinero'),
      ),
      findsOneWidget,
    );
    expect(find.text('96 % de tu dinero'), findsNothing);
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

  testWidgets('the header is a centred title with a «⋯» menu', (tester) async {
    await render(tester);
    expect(find.text('Cuenta'), findsOneWidget);
    // El nombre ya no es un título grande del cuerpo: va en la tarjeta (y en la
    // barra fija al bajar).
    expect(find.text('Banco'), findsOneWidget);
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Editar cuenta'), findsOneWidget);
    await tester.tap(find.text('Ver todos sus movimientos'));
    await tester.pumpAndSettle();
    expect(opened, ['bank']);
  });

  testWidgets('a reader gets no «Editar cuenta» in the menu', (tester) async {
    await render(
      tester,
      workspace: const Workspace(
        id: 'one',
        name: 'Personal',
        currency: 'HNL',
        role: 'viewer',
      ),
    );
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    expect(find.text('Ver todos sus movimientos'), findsOneWidget);
    expect(find.text('Editar cuenta'), findsNothing);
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
    expect(find.text('Saldo, aparte de tu total'), findsOneWidget);
    expect(find.text('Saldo disponible'), findsNothing);
    expect(find.textContaining('de tu dinero'), findsNothing);
  });

  testWidgets('hidden totals hide the share too', (tester) async {
    privacy.setHideTotals(true);
    await render(tester);
    expect(find.textContaining('de tu dinero'), findsNothing);
  });

  testWidgets('transfers from this account and opens its statistics', (
    tester,
  ) async {
    await render(tester, analysis: true);
    await tester.tap(find.text('Transferir'));
    await tester.pumpAndSettle();
    expect(registered, ['transfer:bank']);
    await tester.tap(find.text('Análisis'));
    expect(opened, ['stats:bank']);
  });

  testWidgets('no transfer without another account in that currency', (
    tester,
  ) async {
    await render(tester, shown: account('usd', 'Dólares', 'USD', 120000));
    expect(find.text('Transferir'), findsNothing);
  });
}
