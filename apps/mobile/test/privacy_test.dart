import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';

import 'movements_test.dart' show FakeMovements;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth, FakeFinance;

class DelayedPrivacyStore extends MemoryUsageStore {
  final pending = <String, Completer<bool>>{};
  @override
  Future<bool> hideBalances({String? scope}) =>
      pending[scope]?.future ?? super.hideBalances(scope: scope);
}

/// Qué se oculta con «Ocultar saldos y totales» y con «Ocultar importes de
/// movimientos»: se prueba con la app entera, porque el ámbito de privacidad
/// cuelga de ella y llega a todas las pantallas.
void main() {
  group('the controller', () {
    test('spaces and users retain separate choices after reopening', () async {
      final store = MemoryUsageStore();
      final privacy = PrivacyController(store);
      await privacy.useWorkspace('alice', 'one');
      privacy.setHideTotals(true);
      privacy.setHideAmounts(true);
      await privacy.useWorkspace('alice', 'two');
      expect([privacy.hideTotals, privacy.hideAmounts], [false, false]);
      await privacy.useWorkspace('bob', 'one');
      expect([privacy.hideTotals, privacy.hideAmounts], [false, false]);
      final reopened = PrivacyController(store);
      await reopened.useWorkspace('alice', 'one');
      expect([reopened.hideTotals, reopened.hideAmounts], [true, true]);
      await reopened.useWorkspace('alice', 'two');
      expect([reopened.hideTotals, reopened.hideAmounts], [false, false]);
      privacy.dispose();
      reopened.dispose();
    });

    test('legacy hidden choices migrate only to the first space', () async {
      final store = MemoryUsageStore();
      await store.saveHideBalances(true);
      await store.saveHideAmounts(true);
      final privacy = PrivacyController(store);
      await privacy.useWorkspace('alice', 'one');
      expect([privacy.hideTotals, privacy.hideAmounts], [true, true]);
      await privacy.useWorkspace('alice', 'two');
      expect([privacy.hideTotals, privacy.hideAmounts], [false, false]);
      await privacy.useWorkspace('alice', 'one');
      expect([privacy.hideTotals, privacy.hideAmounts], [true, true]);
      privacy.dispose();
    });

    test('delayed reads cannot overwrite the newly selected space', () async {
      final store = DelayedPrivacyStore();
      final pending = Completer<bool>();
      store.pending[PrivacyController.scopeKey('alice', 'one')] = pending;
      final privacy = PrivacyController(store);
      final first = privacy.useWorkspace('alice', 'one');
      expect([privacy.hideTotals, privacy.hideAmounts], [true, true]);
      await privacy.useWorkspace('alice', 'two');
      expect([privacy.hideTotals, privacy.hideAmounts], [false, false]);
      pending.complete(true);
      await first;
      expect([privacy.hideTotals, privacy.hideAmounts], [false, false]);
      privacy.dispose();
    });

    test('remembers both choices in the store and restores them', () async {
      final store = MemoryUsageStore();
      final privacy = PrivacyController(store);
      expect([privacy.hideTotals, privacy.hideAmounts], [false, false]);
      privacy.setHideTotals(true);
      privacy.setHideAmounts(true);
      await Future<void>.delayed(Duration.zero);
      expect(await store.hideBalances(), isTrue);
      expect(await store.hideAmounts(), isTrue);

      final reopened = PrivacyController(store);
      await reopened.load();
      expect([reopened.hideTotals, reopened.hideAmounts], [true, true]);
    });

    test('the same choice can be saved in every space', () async {
      final store = MemoryUsageStore();
      final privacy = PrivacyController(store);
      const spaces = ['one', 'two', 'three'];
      await privacy.useWorkspace('alice', 'one');
      expect(await privacy.sameIn('alice', spaces), isTrue);
      privacy.setHideAmounts(true);
      expect(await privacy.sameIn('alice', spaces), isFalse);
      await privacy.useIn('alice', spaces);
      expect(await privacy.sameIn('alice', spaces), isTrue);
      privacy.dispose();
      final reopened = PrivacyController(store);
      for (final space in spaces) {
        await reopened.useWorkspace('alice', space);
        expect(
          [reopened.hideTotals, reopened.hideAmounts],
          [false, true],
          reason: space,
        );
      }
      // Lo de otra persona en este teléfono no se toca.
      await reopened.useWorkspace('bob', 'two');
      expect(reopened.hideAmounts, isFalse);
      reopened.dispose();
    });

    test('masks totals and amounts independently', () {
      final privacy = PrivacyController();
      final value = BigInt.from(125000);
      expect(privacy.total(value, 'HNL'), 'L 1,250.00');
      expect(privacy.amount(value, 'HNL', signed: true), '+L 1,250.00');
      privacy.setHideTotals(true);
      expect(privacy.total(value, 'HNL'), maskedAmount);
      expect(privacy.amount(value, 'HNL'), 'L 1,250.00');
      expect(
        privacy.summary(value, 'HNL'),
        maskedAmount,
        reason: 'un total de búsqueda se oculta con cualquiera de las dos',
      );
      privacy.setHideTotals(false);
      privacy.setHideAmounts(true);
      expect(privacy.total(value, 'HNL'), 'L 1,250.00');
      expect(privacy.amount(value, 'HNL'), maskedAmount);
      expect(privacy.summary(value, 'HNL'), maskedAmount);
    });

    test('only notifies when something actually changes', () {
      final privacy = PrivacyController();
      var calls = 0;
      privacy.addListener(() => calls++);
      privacy.setHideTotals(false);
      expect(calls, 0);
      privacy.setHideTotals(true);
      privacy.setHideTotals(true);
      expect(calls, 1);
    });
  });

  group('in the app', () {
    late FakeAuth auth;
    late SessionController session;
    late ThemeController theme;
    late MemoryUsageStore usage;
    late PrivacyController privacy;

    Future<void> render(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      usage = MemoryUsageStore();
      privacy = PrivacyController(usage);
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
          movements: FakeMovements(),
          statistics: FakeStatistics(),
          usage: usage,
          privacy: privacy,
        ),
      );
      await tester.pumpAndSettle();
    }

    tearDown(() async {
      session.dispose();
      theme.dispose();
      await auth.events.close();
    });

    Future<void> go(WidgetTester tester, String tab) async {
      await tester.tap(
        find.descendant(
          of: find.byType(PistoNavBar),
          matching: find.byTooltip(tab),
        ),
      );
      await tester.pumpAndSettle();
    }

    final money = find.textContaining(RegExp(r'[L$]\s?\d'));

    testWidgets('by default nothing is hidden', (tester) async {
      await render(tester);
      expect(find.text('L 25.00'), findsWidgets);
      expect(find.text('••••'), findsNothing);
      await go(tester, 'Movimientos');
      expect(find.text('−L 12.50'), findsWidgets);
    });

    testWidgets(
      'hiding totals masks Inicio, Estadísticas and Cuentas, not the list',
      (tester) async {
        await render(tester);
        privacy.setHideTotals(true);
        await tester.pumpAndSettle();
        // Inicio: saldo, ingresos y gastos del mes y cuentas.
        expect(find.text('L 25.00'), findsNothing);
        expect(find.text('••••'), findsWidgets);
        expect(find.byTooltip('Mostrar saldos'), findsOneWidget);

        await go(tester, 'Estadísticas');
        expect(money, findsNothing, reason: 'ninguna cifra en Estadísticas');
        expect(find.text('••••'), findsWidgets);

        await go(tester, 'Movimientos');
        // Los importes de cada movimiento se siguen viendo.
        expect(find.text('−L 12.50'), findsWidgets);

        await go(tester, 'Más');
        await tester.tap(find.text('Cuentas'));
        await tester.pumpAndSettle();
        expect(find.text('L 25.00'), findsNothing);
        expect(find.text('••••'), findsWidgets);
      },
    );

    testWidgets('hiding amounts masks every movement but keeps the balances', (
      tester,
    ) async {
      await render(tester);
      privacy.setHideAmounts(true);
      await tester.pumpAndSettle();
      expect(find.text('L 25.00'), findsWidgets, reason: 'el saldo se ve');

      await go(tester, 'Movimientos');
      expect(find.text('−L 12.50'), findsNothing);
      expect(find.text('••••'), findsWidgets);

      // El detalle tampoco enseña el importe.
      await tester.tap(find.text('Almuerzo').hitTestable().first);
      await tester.pumpAndSettle();
      expect(find.textContaining('L 12.50'), findsNothing);
    });

    testWidgets(
      'the Inicio eye and the Seguridad switch are the same setting',
      (tester) async {
        await render(tester);
        await tester.tap(find.byTooltip('Ocultar saldos'));
        await tester.pumpAndSettle();
        expect(privacy.hideTotals, isTrue);
        expect(
          await usage.hideBalances(
            scope: PrivacyController.scopeKey('user', 'one'),
          ),
          isTrue,
        );

        await go(tester, 'Más');
        await tester.tap(find.text('Seguridad'));
        await tester.pumpAndSettle();
        // Desde Más también llega la cuenta: se puede cambiar la contraseña.
        expect(find.text('Cambiar contraseña'), findsOneWidget);
        final totals = find.text('Saldos');
        expect(find.text('Ocultos'), findsOneWidget);
        await tester.tap(totals);
        await tester.pumpAndSettle();
        expect(privacy.hideTotals, isFalse);
        expect(
          await usage.hideBalances(
            scope: PrivacyController.scopeKey('user', 'one'),
          ),
          isFalse,
        );

        final amounts = find.text('Importes');
        expect(find.text('Ocultos'), findsNothing);
        await tester.tap(amounts);
        await tester.pumpAndSettle();
        expect(privacy.hideAmounts, isTrue);
        expect(
          await usage.hideAmounts(
            scope: PrivacyController.scopeKey('user', 'one'),
          ),
          isTrue,
        );
      },
    );

    testWidgets('a new app picks up what was saved', (tester) async {
      final saved = MemoryUsageStore();
      await saved.saveHideBalances(true);
      await saved.saveHideAmounts(true);
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
          movements: FakeMovements(),
          statistics: FakeStatistics(),
          usage: saved,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('L 25.00'), findsNothing);
      expect(find.byTooltip('Mostrar saldos'), findsOneWidget);
      privacy = PrivacyController(saved);
    });
  });
}
