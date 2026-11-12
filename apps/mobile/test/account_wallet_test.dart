import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/accounts/account_wallet.dart';
import 'package:money_manager/features/accounts/account_form.dart';
import 'package:money_manager/features/accounts/accounts_screen.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'catalog_test.dart' show CatalogFake, workspace, showForm;
import 'movements_test.dart' show FakeMovements;

List<Account> accounts() => [
  Account(
    id: 'bank',
    name: 'Banco principal',
    currency: 'HNL',
    balance: BigInt.from(2208000),
    included: true,
    archived: false,
    kind: 'bank',
    color: '#35483c',
    cardDesign: 'rings',
  ),
  Account(
    id: 'cash',
    name: 'Efectivo',
    currency: 'HNL',
    balance: BigInt.from(250000),
    included: true,
    archived: false,
    kind: 'cash',
    color: '#dcc99c',
  ),
  Account(
    id: 'credit',
    name: 'Tarjeta de crédito',
    currency: 'USD',
    balance: BigInt.from(-18000),
    included: true,
    archived: false,
    kind: 'credit',
    color: '#2c3038',
    cardDesign: 'gradient',
  ),
];

void main() {
  testWidgets('appearance preview saves the selected design and custom color', (
    tester,
  ) async {
    final finance = CatalogFake();
    await showForm(
      tester,
      AccountForm(workspace: workspace, repository: finance),
    );
    await tester.enterText(find.byType(TextFormField).first, 'Mi banco');
    await tester.ensureVisible(find.text('Anillos'));
    await tester.tap(find.text('Anillos'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextFormField).last);
    await tester.enterText(find.byType(TextFormField).last, '#ffcc33');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(finance.writes.single.body['cardDesign'], 'rings');
    expect(finance.writes.single.body['color'], '#ffcc33');
    expect(finance.accountRows.single.cardDesign, 'rings');
  });
  setUpAll(() async {
    await (FontLoader(
      'Figtree',
    )..addFont(rootBundle.load('assets/fonts/Figtree-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  testWidgets('stack supports touch, swipe in both directions and wraparound', (
    tester,
  ) async {
    var selected = 'bank';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => AccountWalletStack(
              accounts: accounts(),
              selected: selected,
              onSelected: (id) => setState(() => selected = id),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    expect(selected, 'cash');
    await tester.drag(find.byType(AccountWalletStack), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(selected, 'credit');
    await tester.drag(find.byType(AccountWalletStack), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(selected, 'bank');
    await tester.drag(find.byType(AccountWalletStack), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(selected, 'credit');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'carousel filters actual requests, preserves kind and clears the account',
    (tester) async {
      final finance = CatalogFake()..accountRows.addAll(accounts());
      final movements = FakeMovements();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MovementsScreen(
              workspace: workspace,
              finance: finance,
              repository: movements,
              showCreateButton: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Gastos'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(movements.filters.last['accountId'], 'bank');
      expect(movements.filters.last['kind'], 'expense');
      await tester.drag(find.byType(PageView), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(movements.filters.last.containsKey('accountId'), false);
      expect(movements.filters.last['kind'], 'expense');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('wallet masks balances and fits large text without animation', (
    tester,
  ) async {
    final privacy = PrivacyController()..setHideTotals(true);
    addTearDown(privacy.dispose);
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: PrivacyScope(controller: privacy, child: child!),
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountWalletStack(
              accounts: accounts(),
              selected: 'bank',
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('L 22,080.00'), findsNothing);
    expect(find.text('••••'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    for (final module in ['accounts', 'movements']) {
      testWidgets('$module renders in ${brightness.name}', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final finance = CatalogFake()..accountRows.addAll(accounts());
        const capture = ValueKey('wallet-capture');
        await tester.pumpWidget(
          RepaintBoundary(
            key: capture,
            child: MaterialApp(
              theme: pistoTheme(brightness),
              home: Scaffold(
                body: module == 'accounts'
                    ? AccountsScreen(repository: finance, workspace: workspace)
                    : MovementsScreen(
                        workspace: workspace,
                        finance: finance,
                        repository: FakeMovements(),
                        showCreateButton: false,
                      ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        const directory = String.fromEnvironment('WALLET_CAPTURES');
        if (directory.isNotEmpty) {
          await tester.runAsync(() async {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(capture),
            );
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(directory).create(recursive: true);
            await File('$directory/$module-${brightness.name}.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      });
    }
  }
}
