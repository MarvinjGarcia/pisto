import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/home/home_wallet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

Account _account(String id, String name, int balance, {String? color}) =>
    Account.fromJson({
      'id': id,
      'name': name,
      'currency': 'HNL',
      'kind': 'cash',
      'color': color,
      'balance_minor': '$balance',
      'include_in_total': true,
      'archived_at': null,
    });

void main() {
  final accounts = [
    _account('a', 'Efectivo', 250000),
    _account('b', 'Banco Atlántida', 1220000, color: '#2A78D6'),
    _account('c', 'Tarjeta Visa', -81400),
  ];

  Future<int> render(
    WidgetTester tester, {
    bool reduceMotion = false,
    bool hide = false,
  }) async {
    var opened = 0;
    final privacy = PrivacyController();
    if (hide) privacy.setHideTotals(true);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: PrivacyScope(controller: privacy, child: child!),
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeWallet(
              accounts: accounts,
              onOpenAccounts: () => opened++,
            ),
          ),
        ),
      ),
    );
    return opened;
  }

  testWidgets('starts folded, opens like a fan and folds back', (tester) async {
    await render(tester);
    expect(find.text('3 cuentas'), findsOneWidget);
    expect(find.text('Efectivo'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('home-wallet-toggle')));
    await tester.pump(const Duration(milliseconds: 120));
    // A medio abrir: ya asoma, pero todavía no ocupa todo su alto.
    final midway = tester.getSize(find.byType(HomeWallet)).height;
    await tester.pumpAndSettle();
    final open = tester.getSize(find.byType(HomeWallet)).height;
    expect(midway, lessThan(open));
    for (final name in ['Efectivo', 'Banco Atlántida', 'Tarjeta Visa']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('L 2,500.00'), findsOneWidget);
    expect(find.text('−L 814.00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-wallet-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Efectivo'), findsNothing);
  });

  testWidgets('with reduced motion it opens at once', (tester) async {
    await render(tester, reduceMotion: true);
    await tester.tap(find.byKey(const ValueKey('home-wallet-toggle')));
    await tester.pump();
    expect(find.text('Banco Atlántida'), findsOneWidget);
    // Ya está en su alto final: no hay abanico que esperar.
    final now = tester.getSize(find.byType(HomeWallet)).height;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HomeWallet)).height, now);
  });

  testWidgets('hidden balances stay masked inside the fan', (tester) async {
    await render(tester, hide: true);
    await tester.tap(find.byKey(const ValueKey('home-wallet-toggle')));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'\d\.\d\d')), findsNothing);
    expect(find.text('••••'), findsNWidgets(3));
  });
}
