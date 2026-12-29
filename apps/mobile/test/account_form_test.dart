import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/accounts/account_form.dart';
import 'package:money_manager/features/accounts/account_wallet.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'catalog_test.dart' show CatalogFake, workspace;
import 'more_screen_test.dart' show loadFonts;

/// Un servidor que rechaza el ajuste si el saldo no es el que se esperaba.
class _Finance extends CatalogFake {
  final tries = <Map<String, Object?>>[];
  Object? failSave, failLoad;

  @override
  Future<List<Account>> accounts(String workspaceId) async {
    if (failLoad case final error?) throw error;
    return super.accounts(workspaceId);
  }

  @override
  Future<Account> saveAccount(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async {
    tries.add(Map.of(data));
    if (failSave case final error?) throw error;
    final expected = data['expectedBalanceMinor'];
    if (expected != null && expected != accountRows.single.balance.toString()) {
      throw const ApiException('El registro cambió.', status: 409);
    }
    return super.saveAccount(workspaceId, data, id: id);
  }
}

Account _account(int balance, {String kind = 'bank'}) => Account(
  id: 'a',
  name: 'BAC ahorro',
  currency: 'HNL',
  balance: BigInt.from(balance),
  included: true,
  archived: false,
  kind: kind,
);

void main() {
  late _Finance finance;
  late PrivacyController privacy;
  bool? result;

  setUp(() {
    finance = _Finance();
    privacy = PrivacyController();
    result = null;
  });

  Future<void> open(
    WidgetTester tester, {
    Account? account,
    Workspace space = workspace,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (account != null) finance.accountRows.add(account);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        builder: (context, child) =>
            PrivacyScope(controller: privacy, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showAccountEditor(
                context,
                workspace: space,
                repository: finance,
                account: account,
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  final name = find.byType(TextFormField).at(0);
  final amount = find.byType(TextFormField).at(1);
  final sheet = find.byType(AccountForm);

  Future<void> type(WidgetTester tester, String keys) async {
    for (final key in keys.split('')) {
      await tester.tap(find.byKey(amountKeypadKey(key)));
      await tester.pump();
    }
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  BigInt onCard(WidgetTester tester) => tester
      .widget<AccountWalletCard>(find.byType(AccountWalletCard))
      .account
      .balance;

  group('closing with something written', () {
    final ways = <String, Future<void> Function(WidgetTester)>{
      'the ×': (tester) => tester.tap(find.byTooltip('Cerrar editor')),
      'Cancelar': (tester) => tester.tap(find.text('Cancelar')),
      'back': (tester) => tester.binding.handlePopRoute(),
      'dragging': (tester) =>
          tester.drag(find.text('Nueva cuenta'), const Offset(0, 300)),
    };
    for (final MapEntry(:key, :value) in ways.entries) {
      testWidgets('with $key asks first', (tester) async {
        await open(tester);
        await tester.enterText(name, 'BAC nómina');
        await tester.pumpAndSettle();
        await value(tester);
        await tester.pumpAndSettle();
        expect(find.text('¿Descartar cambios?'), findsOneWidget);
        await tester.tap(find.text('Seguir editando'));
        await tester.pumpAndSettle();
        expect(find.text('BAC nómina'), findsWidgets);
        // La hoja vuelve a su sitio, no se queda a medio bajar.
        expect(tester.getBottomLeft(sheet).dy, 844);
        await value(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Descartar'));
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(result, isFalse);
      });

      testWidgets('with $key just closes if nothing was touched', (
        tester,
      ) async {
        await open(tester);
        await value(tester);
        await tester.pumpAndSettle();
        expect(find.text('¿Descartar cambios?'), findsNothing);
        expect(sheet, findsNothing);
      });
    }

    testWidgets('leaving without an answer from the server says so', (
      tester,
    ) async {
      finance.failSave = const ApiException('Sin respuesta');
      await open(tester);
      await tester.enterText(name, 'BAC');
      await save(tester);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No sabemos si la cuenta'), findsOneWidget);
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(result, isNull, reason: 'hay que mirar la lista');
    });

    testWidgets('back leaves the design first', (tester) async {
      await open(tester);
      await tester.tap(find.text('Diseño'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(find.text('Diseño'), findsOneWidget);
    });
  });

  group('the balance', () {
    testWidgets('is typed on the keypad and seen on the card', (tester) async {
      await open(tester);
      expect(find.byType(AmountKeypad), findsNothing);
      await tester.enterText(name, 'BAC ahorro');
      await tester.tap(amount);
      await tester.pumpAndSettle();
      await type(tester, '18450.5');
      expect(find.text('18,450.5'), findsOneWidget);
      expect(onCard(tester), BigInt.from(1845050));
      await save(tester);
      expect(finance.tries.single['openingBalanceMinor'], '1845050');
    });

    testWidgets('accepts thousands separators, however they come', (
      tester,
    ) async {
      await open(tester);
      for (final (pasted, minor) in [
        ('1,500.00', 150000),
        ('18.450,00', 1845000),
        ('1500', 150000),
      ]) {
        await tester.enterText(amount, '');
        await tester.enterText(amount, pasted);
        await tester.pump();
        expect(onCard(tester), BigInt.from(minor), reason: pasted);
      }
    });

    testWidgets('empty is zero in a new account', (tester) async {
      await open(tester);
      await tester.enterText(name, 'Nueva');
      await save(tester);
      expect(finance.tries.single['openingBalanceMinor'], '0');
    });

    testWidgets('of a credit card is what you owe', (tester) async {
      await open(tester);
      expect(find.text('¿Cuánto hay hoy?'), findsOneWidget);
      await tester.enterText(name, 'Visa nueva');
      await tester.pumpAndSettle();
      expect(find.text('¿Cuánto debes hoy?'), findsOneWidget);
      await tester.tap(amount);
      await tester.pumpAndSettle();
      await type(tester, '5000');
      expect(find.text('Debes'), findsOneWidget);
      await save(tester);
      expect(finance.tries.single['openingBalanceMinor'], '-500000');
    });

    testWidgets('can be in your favour, and the kind stops changing it', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Tarjeta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tengo saldo a favor'));
      await tester.pumpAndSettle();
      await tester.enterText(amount, '50');
      await tester.enterText(name, 'Visa');
      await tester.pumpAndSettle();
      expect(find.text('¿Cuánto tienes a favor?'), findsOneWidget);
      await save(tester);
      expect(finance.tries.single['openingBalanceMinor'], '5000');
    });

    testWidgets('of an account with money keeps its sign as a card', (
      tester,
    ) async {
      await open(tester, account: _account(500000));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Tarjeta'));
      await tester.pumpAndSettle();
      await save(tester);
      expect(finance.tries.single.containsKey('balanceMinor'), isFalse);
    });

    testWidgets('the first key replaces the one it had', (tester) async {
      await open(tester, account: _account(1845000));
      expect(find.text('18,450.00'), findsOneWidget);
      await tester.tap(amount);
      await tester.pumpAndSettle();
      await type(tester, '9');
      expect(onCard(tester), BigInt.from(900));
    });

    testWidgets('says how big the adjustment is before saving', (tester) async {
      await open(tester, account: _account(1845000));
      await tester.enterText(amount, '18,200.00');
      await tester.pump();
      expect(
        find.text('Al guardar se anota un ajuste de −L 250.00, como gasto.'),
        findsOneWidget,
      );
      await tester.enterText(amount, '');
      await save(tester);
      expect(finance.tries, isEmpty);
      expect(find.textContaining('Escribe cuánto hay'), findsOneWidget);
      await tester.enterText(amount, '19000');
      await tester.pump();
      expect(find.textContaining('+L 550.00, como ingreso'), findsOneWidget);
      await save(tester);
      expect(finance.tries.single['balanceMinor'], '1900000');
      expect(finance.tries.single['expectedBalanceMinor'], '1845000');
    });

    testWidgets('huge ones can still be edited', (tester) async {
      await open(tester, account: _account(123456789012300));
      await tester.tap(amount);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(amountKeypadKey(amountKeypadDelete)));
      await tester.pump();
      await type(tester, '1234567890123');
      expect(find.text('1,234,567,890,123'), findsOneWidget);
    });
  });

  group('hidden balances', () {
    setUp(() => privacy.setHideTotals(true));

    testWidgets('stay hidden while editing', (tester) async {
      await open(tester, account: _account(-1845000));
      expect(find.textContaining('18,450'), findsNothing);
      expect(find.text('¿Cuánto hay hoy?'), findsOneWidget);
      expect(find.text('Déjalo vacío para no cambiarlo.'), findsOneWidget);
      await tester.enterText(name, 'Otro nombre');
      await save(tester);
      expect(finance.tries.single.containsKey('balanceMinor'), isFalse);
    });

    testWidgets('can be changed without giving away the difference', (
      tester,
    ) async {
      await open(tester, account: _account(1845000));
      await tester.enterText(amount, '100');
      await tester.pump();
      expect(find.textContaining('L 18,350'), findsNothing);
      await save(tester);
      expect(finance.tries.single['balanceMinor'], '10000');
      expect(finance.tries.single['expectedBalanceMinor'], '1845000');
    });
  });

  group('the balance changed meanwhile', () {
    Future<void> edit(WidgetTester tester) async {
      await open(tester, account: _account(1845000));
      await tester.enterText(name, 'BAC nómina');
      await tester.enterText(amount, '18200');
      finance.accountRows
        ..clear()
        ..add(_account(1800000));
      await save(tester);
    }

    testWidgets('shows the new one and saves against it', (tester) async {
      await edit(tester);
      expect(find.textContaining('ahora es L 18,000.00'), findsOneWidget);
      // Sigue abierto a cambios y con lo escrito.
      expect(tester.widget<TextFormField>(amount).enabled, isTrue);
      expect(find.text('BAC nómina'), findsWidgets);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('+L 200.00, como ingreso'), findsOneWidget);
      await save(tester);
      expect(sheet, findsNothing);
      expect(finance.tries.last['expectedBalanceMinor'], '1800000');
      expect(
        finance.tries.last['adjustmentOperationId'],
        isNot(finance.tries.first['adjustmentOperationId']),
      );
      expect(result, isTrue);
    });

    testWidgets('without a connection to read it, reads it when saving', (
      tester,
    ) async {
      finance.failLoad = const ApiException('Sin conexión');
      await edit(tester);
      expect(find.textContaining('no pudimos leer el nuevo'), findsOneWidget);
      finance.failLoad = null;
      await save(tester);
      expect(finance.tries, hasLength(1), reason: 'primero se enseña');
      expect(find.textContaining('ahora es L 18,000.00'), findsOneWidget);
      await save(tester);
      expect(sheet, findsNothing);
    });

    testWidgets('and it was archived: nothing to adjust', (tester) async {
      await open(tester, account: _account(1845000));
      await tester.enterText(amount, '18200');
      finance.accountRows.clear();
      finance.failSave = const ApiException('El registro cambió.', status: 409);
      await save(tester);
      expect(find.textContaining('ya no está abierta'), findsOneWidget);
    });
  });

  testWidgets('a space in a currency the server rejects starts in lempiras', (
    tester,
  ) async {
    const quetzal = Workspace(
      id: 'ws',
      name: 'Guate',
      currency: 'GTQ',
      role: 'owner',
    );
    await open(tester, space: quetzal);
    await tester.enterText(name, 'Cuenta');
    await save(tester);
    expect(finance.tries.single['currency'], 'HNL');
  });

  testWidgets('every kind is in full view, also on a narrow phone', (
    tester,
  ) async {
    await open(tester, size: const Size(320, 640));
    for (final kind in [
      'Efectivo',
      'Banco',
      'Cooperativa',
      'Tarjeta',
      'Otra',
    ]) {
      final chip = tester.getRect(find.widgetWithText(ChoiceChip, kind));
      expect(chip.left, greaterThanOrEqualTo(0), reason: kind);
      expect(chip.right, lessThanOrEqualTo(320), reason: kind);
    }
    // El teclado cabe con el saldo encima.
    await tester.ensureVisible(amount);
    await tester.pumpAndSettle();
    await tester.tap(amount);
    await tester.pumpAndSettle();
    expect(find.byType(AmountKeypad), findsOneWidget);
    expect(
      tester.getBottomLeft(amount).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(AmountKeypad)).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text fits, on the data and on the design', (tester) async {
    await tester.runAsync(loadFonts);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (width, scale) in [(320.0, 1.3), (390.0, 2.0), (320.0, 2.0)]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      finance.accountRows.clear();
      await open(tester, account: _account(1845000), size: Size(width, 844));
      final reason = '$width ×$scale';
      final onCard = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.descendant(
            of: find.byType(AccountWalletCard),
            matching: find.text('BAC ahorro'),
          ),
          matching: find.byType(RichText),
        ),
      );
      expect(onCard.didExceedMaxLines, isFalse, reason: reason);
      await tester.tap(find.text('Diseño'));
      await tester.pumpAndSettle();
      expect(find.text('Personalizar'), findsOneWidget, reason: reason);
      expect(tester.takeException(), isNull, reason: reason);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
