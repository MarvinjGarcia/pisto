import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/home/home_wallet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

/// Errores que encontró la revisión final del rediseño.
void main() {
  List<Account> six() => [
    for (var i = 0; i < 6; i++)
      Account(
        id: 'a$i',
        name: 'Cuenta $i',
        currency: 'HNL',
        balance: BigInt.from(100000 * (i + 1)),
        included: true,
        archived: false,
        kind: 'bank',
      ),
  ];

  testWidgets(
    'with reduced animations and more than four accounts the deck swipes',
    (tester) async {
      var selected = 'a0';
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => SingleChildScrollView(
                  child: HomeWallet(
                    accounts: six(),
                    selected: selected,
                    onSelected: (id) => setState(() => selected = id),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(homeWalletFrontKey('a0')),
        const Offset(-400, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(selected, 'a1');
      expect(find.byKey(homeWalletFrontKey('a1')), findsOneWidget);
    },
  );
}
