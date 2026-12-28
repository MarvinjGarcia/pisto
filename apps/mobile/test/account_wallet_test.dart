import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/accounts/account_wallet.dart';
import 'package:money_manager/features/accounts/account_picker.dart';
import 'package:money_manager/features/movements/movement_filters.dart';
import 'package:money_manager/features/accounts/account_form.dart';
import 'package:money_manager/features/accounts/accounts_screen.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'movement_filter_helpers.dart';
import 'catalog_test.dart' show CatalogFake, workspace, showForm;
import 'movements_test.dart' show FakeMovements;

class _SinglePageMovements extends FakeMovements {
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    return MovementPage({'items': [], 'total': 0, 'summary': []});
  }
}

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

class _PendingAccountSave extends CatalogFake {
  final saveResult = Completer<Account>();
  @override
  Future<Account> saveAccount(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) => saveResult.future;
}

void main() {
  testWidgets(
    'sheet keeps save visible above the keyboard and preserves tabs',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await showForm(
        tester,
        AccountForm(workspace: workspace, repository: CatalogFake()),
      );
      await tester.enterText(
        find.byType(TextFormField).first,
        'Cuenta de prueba',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(find.byType(AccountWalletCard), findsNothing);
      expect(tester.getBottomLeft(find.text('Guardar')).dy, lessThan(544));
      await tester.tap(find.text('Diseño'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cuenta'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Cuenta de prueba',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a pending save cannot be dismissed or submitted twice', (
    tester,
  ) async {
    final finance = _PendingAccountSave();
    await showForm(
      tester,
      AccountForm(workspace: workspace, repository: finance),
    );
    await tester.enterText(find.byType(TextFormField).first, 'Mi cuenta');
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, LucideIcons.x))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Cancelar'))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(AccountForm), findsOneWidget);
    finance.saveResult.complete(accounts().first);
    await tester.pumpAndSettle();
    expect(find.byType(AccountForm), findsNothing);
  });

  testWidgets('dragging the header down closes the editor, not while saving', (
    tester,
  ) async {
    final finance = _PendingAccountSave();
    await showForm(
      tester,
      AccountForm(workspace: workspace, repository: finance),
    );
    // Un tirón corto no la cierra: vuelve a su sitio.
    await tester.drag(find.text('Nueva cuenta'), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(find.byType(AccountForm), findsOneWidget);
    // Mientras guarda, tampoco.
    await tester.enterText(find.byType(TextFormField).first, 'Mi cuenta');
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    await tester.drag(find.text('Nueva cuenta'), const Offset(0, 300));
    // (El indicador de guardado gira sin parar: se avanza un rato fijo.)
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(AccountForm), findsOneWidget);
    finance.saveResult.complete(accounts().first);
    await tester.pumpAndSettle();
    expect(find.byType(AccountForm), findsNothing);

    // Sin nada pendiente, arrastrar hacia abajo la cierra.
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Nueva cuenta'), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.byType(AccountForm), findsNothing);
  });

  test('the last four digits come from the account name', () {
    expect(accountDigits('BAC 0045821'), '5821');
    expect(accountDigits('Visa 4821'), '4821');
    expect(accountDigits('Cuenta 12-3456-78901'), '8901');
    // Un año o un número corto no son un número de cuenta.
    expect(accountDigits('Ahorro 2025'), isNull);
    expect(accountDigits('Elga 123'), isNull);
    expect(accountDigits('Efectivo'), isNull);
  });

  testWidgets(
    'the card shows the digits taken from the name, nothing to type',
    (tester) async {
      final finance = CatalogFake();
      await showForm(
        tester,
        AccountForm(workspace: workspace, repository: finance),
      );
      await tester.enterText(find.byType(TextFormField).first, 'BAC 0045821');
      await tester.pump();
      expect(
        find.text('•••• 5821'),
        findsOneWidget,
        reason: 'en la vista previa',
      );
      await tester.tap(find.text('Diseño'));
      await tester.pumpAndSettle();
      expect(find.textContaining('dígitos'), findsNothing);
      await tester.ensureVisible(find.text('Topográfico'));
      await tester.tap(find.text('Topográfico'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(finance.writes.single.body.containsKey('cardLast4'), isFalse);
      expect(finance.writes.single.body['cardDesign'], 'topo');
    },
  );

  testWidgets('appearance preview saves the selected design and custom color', (
    tester,
  ) async {
    final finance = CatalogFake();
    await showForm(
      tester,
      AccountForm(workspace: workspace, repository: finance),
    );
    await tester.enterText(find.byType(TextFormField).first, 'Mi banco');
    await tester.tap(find.text('Diseño'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ondas'));
    await tester.tap(find.text('Ondas'));
    await tester.pumpAndSettle();
    // El color a medida está plegado detrás de «Personalizar».
    await tester.ensureVisible(find.text('Personalizar'));
    await tester.tap(find.text('Personalizar'));
    await tester.pumpAndSettle();
    tester.widget<Slider>(find.byType(Slider).at(0)).onChanged!(.6);
    await tester.pump();
    tester.widget<Slider>(find.byType(Slider).at(1)).onChanged!(.8);
    await tester.pump();
    tester.widget<Slider>(find.byType(Slider).at(2)).onChanged!(.9);
    await tester.pumpAndSettle();
    final color =
        '#${HSVColor.fromAHSV(1, 216, .8, .9).toColor().toARGB32().toRadixString(16).substring(2)}';
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(finance.writes.single.body['cardDesign'], 'waves');
    expect(finance.writes.single.body['color'], color);
    expect(finance.accountRows.single.cardDesign, 'waves');
  });
  setUpAll(() async {
    await (FontLoader(
      'Gabarito',
    )..addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  testWidgets('stack supports touch, swipes to the card behind and wraps', (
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
    // Hacia la derecha también: la de delante se va al fondo y pasa la de
    // detrás, como en una pila de verdad.
    await tester.drag(find.byType(AccountWalletStack), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(selected, 'cash');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the account filter in Movimientos keeps the type', (
    tester,
  ) async {
    final finance = CatalogFake()..accountRows.addAll(accounts());
    final movements = _SinglePageMovements();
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
    // Ya no hay billetera de tarjetas en Movimientos: la cuenta es un filtro.
    expect(find.byType(AccountWalletCard), findsNothing);
    expect(find.text('Todas las cuentas'), findsNothing);
    await chooseKind(tester, 'expense');
    await tester.pumpAndSettle();
    final requests = movements.filters.length;
    Future<void> choose(String id) async {
      await tester.tap(find.byKey(movementFilterKey('cuenta')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(accountPickerOptionKey(id)));
      await tester.pumpAndSettle();
    }

    await choose('bank');
    expect(movements.filters.length, requests + 1);
    expect(movements.filters.last['accountId'], 'bank');
    expect(movements.filters.last['kind'], 'expense');
    await choose('credit');
    expect(movements.filters.last['accountId'], 'credit');
    // Su «×» vuelve a todas las cuentas, con el mismo tipo.
    await tester.tap(find.byKey(movementFilterClearKey('cuenta')));
    await tester.pumpAndSettle();
    expect(movements.filters.length, requests + 3);
    expect(movements.filters.last.containsKey('accountId'), false);
    expect(movements.filters.last['kind'], 'expense');
    expect(tester.takeException(), isNull);
  });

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
    for (final module in [
      'accounts',
      'movements',
      'editor',
      'design',
      'colors',
    ]) {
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
              debugShowCheckedModeBanner: false,
              theme: pistoTheme(brightness),
              home: Scaffold(
                body: module != 'movements'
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
        if (module == 'editor' || module == 'design' || module == 'colors') {
          await tester.scrollUntilVisible(find.text('Editar cuenta'), 150);
          await tester.tap(find.text('Editar cuenta'));
          await tester.pumpAndSettle();
          if (module == 'design' || module == 'colors') {
            await tester.tap(find.text('Diseño'));
            await tester.pumpAndSettle();
            if (module == 'colors') {
              await tester.ensureVisible(find.text('Puntos'));
              await tester.tap(find.text('Puntos'));
              await tester.pumpAndSettle();
            }
          }
        }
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
