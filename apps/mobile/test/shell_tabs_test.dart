import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/movements/batch/batch_add_sheet.dart';
import 'package:money_manager/features/movements/movement_flow.dart';
import 'package:money_manager/features/movements/movement_saved.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/shortcuts/app_shortcuts.dart';
import 'package:money_manager/core/mascot/achievements.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'movement_filter_helpers.dart';
import 'amount_helpers.dart';

import 'movements_test.dart' show FakeMovements, record;
import 'navigation_test.dart' show ViewerFinance;
import 'quick_add_test.dart' show QuickFinance, ScriptedMovements;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth, FakeFinance;

/// Accesos directos falsos: guardan el aviso de la app y lo que se les pide.
class FakeShortcuts implements AppShortcuts {
  void Function(String type)? handler;
  final available = <bool>[];
  @override
  void listen(void Function(String type) onAction) => handler = onAction;
  @override
  Future<void> setAvailable(bool value) async => available.add(value);
  void fire(String type) => handler!(type);
}

/// La app se abrió desde el acceso directo: el aviso llega antes de que los
/// espacios hayan cargado.
class ColdStartShortcuts extends FakeShortcuts {
  @override
  void listen(void Function(String type) onAction) {
    super.listen(onAction);
    onAction(AppShortcuts.addExpense);
  }
}

/// Una actualización puede fallar sin que la pantalla pierda lo que muestra.
class FlakyMovements extends FakeMovements {
  bool failNext = false;
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    if (failNext) {
      failNext = false;
      filters.add(Map.of(query));
      throw const ApiException('Sin conexión', status: 503);
    }
    return super.movements(workspace, query);
  }
}

void main() {
  late FakeAuth auth;
  late FakeFinance finance;
  late SessionController session;
  late ThemeController theme;
  late FakeMovements movements;
  late FakeStatistics statistics;
  late FakeShortcuts shortcuts;
  var now = DateTime(2026, 10, 10, 9);

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> render(
    WidgetTester tester, {
    FakeFinance? repository,
    FakeMovements? repo,
    FakeShortcuts? shortcutsOverride,
    bool full = true,
  }) async {
    tall(tester);
    now = DateTime(2026, 10, 10, 9);
    auth = FakeAuth('user');
    finance = repository ?? FakeFinance();
    session = SessionController(auth);
    theme = ThemeController(persist: false);
    movements = repo ?? FakeMovements();
    statistics = FakeStatistics();
    shortcuts = shortcutsOverride ?? FakeShortcuts();
    await tester.pumpWidget(
      MoneyManagerApp(
        session: session,
        repository: finance,
        theme: theme,
        movements: full ? movements : null,
        statistics: full ? statistics : null,
        shortcuts: shortcuts,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    session.dispose();
    theme.dispose();
    await auth.events.close();
  });

  Finder tab(String label) => find.descendant(
    of: find.byType(PistoNavBar),
    matching: find.byTooltip(label),
  );

  Future<void> go(WidgetTester tester, String label) async {
    await tester.tap(tab(label));
    await tester.pumpAndSettle();
  }

  /// Cargas de la lista de Movimientos: su primera página, no las siguientes ni
  /// las consultas de Inicio (piden 3, y 1 para el mes de la tarjeta) o del
  /// registro rápido (piden 100).
  int listRequests() => movements.filters
      .where(
        (f) =>
            f['offset'] == '0' &&
            f.containsKey('includeCancelled') &&
            !const {'1', '3', '100'}.contains(f['limit']),
      )
      .length;

  /// Registra un gasto desde el botón «+». Con [settle] falso se avanza solo lo
  /// justo para cerrar la hoja y así ver la celebración antes de que se vaya.
  Future<void> quickSave(
    WidgetTester tester, {
    String keys = '5',
    bool settle = true,
  }) async {
    await tester.tap(find.byTooltip('Registrar movimiento'));
    await tester.pumpAndSettle();
    await fillMovement(tester, amount: keys);
    await tester.tap(find.text('Guardar gasto'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
  }

  group('tabs stay alive', () {
    testWidgets('a section is only built when it is first opened', (
      tester,
    ) async {
      await render(tester);
      expect(listRequests(), 0);
      final before = statistics.requests.length;
      await go(tester, 'Movimientos');
      expect(listRequests(), 1);
      expect(
        statistics.requests.length,
        before,
        reason: 'Estadísticas sigue sin abrirse',
      );
      await go(tester, 'Estadísticas');
      expect(statistics.requests.length, greaterThan(before));
    });

    testWidgets('coming back keeps the filter, and asks nothing new', (
      tester,
    ) async {
      await render(tester);
      await go(tester, 'Movimientos');
      await chooseKind(tester, 'expense');
      await tester.pumpAndSettle();
      expect(movements.filters.last['kind'], 'expense');
      final requests = movements.filters.length;
      await go(tester, 'Billetera');
      await go(tester, 'Movimientos');
      expect(movements.filters.length, requests);
      expect(filterLabel(tester, 'tipo'), 'Gastos');
    });

    testWidgets('tapping the current tab refreshes it and keeps the filter', (
      tester,
    ) async {
      await render(tester);
      await go(tester, 'Movimientos');
      await chooseKind(tester, 'expense');
      await tester.pumpAndSettle();
      final before = listRequests();
      await go(tester, 'Movimientos');
      expect(listRequests(), before + 1);
      expect(movements.filters.last['kind'], 'expense');
      // Pide lo que ya estaba cargado (26) para que la lista no se acorte.
      final firstPage = movements.filters.lastWhere(
        (f) => f['offset'] == '0' && !const {'1', '3'}.contains(f['limit']),
      );
      expect(firstPage['limit'], '26');
      expect(filterLabel(tester, 'tipo'), 'Gastos');
    });

    testWidgets('a refresh keeps what is on screen while it loads', (
      tester,
    ) async {
      await render(tester);
      final pending = Completer<List<Account>>();
      finance.pending['one'] = pending;
      await tester.tap(tab('Billetera'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Tienes en total'), findsOneWidget);
      expect(find.bySemanticsLabel('Cargando tu resumen…'), findsNothing);
      finance.pending.clear();
      pending.complete([]);
      await tester.pumpAndSettle();
    });

    testWidgets('a failed refresh does not wipe the list', (tester) async {
      final flaky = FlakyMovements();
      await render(tester, repo: flaky);
      await go(tester, 'Movimientos');
      final shown = find.text('Almuerzo').evaluate().length;
      expect(shown, greaterThan(0));
      flaky.failNext = true;
      await go(tester, 'Movimientos');
      expect(find.text('Almuerzo').evaluate().length, shown);
      expect(
        find.text('No pudimos cargar o actualizar los movimientos.'),
        findsNothing,
      );
    });

    testWidgets('a hidden tab is refreshed once, when it is shown again', (
      tester,
    ) async {
      await render(tester, repository: QuickFinance());
      await go(tester, 'Movimientos');
      await go(tester, 'Billetera');
      final before = listRequests();
      await quickSave(tester);
      expect(movements.saves, hasLength(1));
      expect(listRequests(), before, reason: 'oculta: aún no se actualiza');
      await go(tester, 'Movimientos');
      expect(listRequests(), before + 1);
      await go(tester, 'Billetera');
      await go(tester, 'Movimientos');
      expect(listRequests(), before + 1, reason: 'ya está al día');
    });

    testWidgets(
      'a cancellation in Movimientos refreshes Inicio when it is shown',
      (tester) async {
        await render(tester, repository: QuickFinance());
        await go(tester, 'Movimientos');
        final before = statistics.requests.length;
        await tester.drag(find.text('Almuerzo').first, const Offset(-600, 0));
        await tester.pumpAndSettle();
        expect(movements.cancellations, 1);
        expect(
          statistics.requests.length,
          before,
          reason: 'Inicio sigue oculto',
        );
        await go(tester, 'Billetera');
        expect(statistics.requests.length, greaterThan(before));
      },
    );

    testWidgets('a tab untouched for a while is refreshed when shown', (
      tester,
    ) async {
      await render(tester);
      await go(tester, 'Movimientos');
      await go(tester, 'Billetera');
      final before = listRequests();
      now = now.add(const Duration(minutes: 4));
      await go(tester, 'Movimientos');
      expect(listRequests(), before, reason: 'todavía reciente');
      await go(tester, 'Billetera');
      now = now.add(const Duration(minutes: 6));
      await go(tester, 'Movimientos');
      expect(listRequests(), before + 1);
    });

    testWidgets('another workspace starts every section from scratch', (
      tester,
    ) async {
      await render(tester);
      await go(tester, 'Movimientos');
      await chooseKind(tester, 'expense');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar espacio'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Respaldo').last);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10)); // Cierra la hoja.
      await tester.pumpAndSettle();
      expect(movements.filters.last.containsKey('kind'), isFalse);
      expect(filterLabel(tester, 'tipo'), 'Tipo');
    });
  });

  group('shortcut «Registrar gasto»', () {
    testWidgets('is offered to editors and opens the quick add', (
      tester,
    ) async {
      await render(tester);
      expect(shortcuts.available.last, isTrue);
      shortcuts.fire('otro');
      await tester.pumpAndSettle();
      expect(find.byKey(movementFlowScreenKey), findsNothing);
      shortcuts.fire(AppShortcuts.addExpense);
      await tester.pumpAndSettle();
      expect(find.byKey(movementFlowScreenKey), findsOneWidget);
      shortcuts.fire(AppShortcuts.addExpense);
      await tester.pumpAndSettle();
      expect(
        find.byKey(movementFlowScreenKey),
        findsOneWidget,
        reason: 'no se duplica',
      );
    });

    testWidgets('viewers and apps without movements do not get it', (
      tester,
    ) async {
      await render(tester, repository: ViewerFinance());
      expect(shortcuts.available.last, isFalse);
      shortcuts.fire(AppShortcuts.addExpense);
      await tester.pumpAndSettle();
      expect(find.byKey(movementFlowScreenKey), findsNothing);
    });

    // El mosaico de Ajustes rápidos y el widget llegan por este mismo camino
    // pero siempre están a la vista: a un lector se le explica por qué no pasa nada.
    testWidgets('a viewer who taps the tile or widget is told why', (
      tester,
    ) async {
      await render(tester, repository: ViewerFinance());
      expect(find.textContaining('solo lectura'), findsNothing);
      shortcuts.fire(AppShortcuts.addExpense);
      await tester.pumpAndSettle();
      expect(find.byKey(movementFlowScreenKey), findsNothing);
      expect(
        find.text(
          'Este espacio es de solo lectura: no puedes registrar movimientos.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an editor is not told anything, the quick add just opens', (
      tester,
    ) async {
      await render(tester);
      shortcuts.fire(AppShortcuts.addExpense);
      await tester.pumpAndSettle();
      expect(find.byKey(movementFlowScreenKey), findsOneWidget);
      expect(find.textContaining('solo lectura'), findsNothing);
    });

    testWidgets('is withdrawn when the module is missing', (tester) async {
      await render(tester, full: false);
      expect(shortcuts.available.last, isFalse);
    });

    testWidgets('opening the app from it waits for the workspace', (
      tester,
    ) async {
      await render(tester, shortcutsOverride: ColdStartShortcuts());
      expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    });

    testWidgets('follows the role of the workspace that is selected', (
      tester,
    ) async {
      await render(tester);
      expect(shortcuts.available.last, isTrue);
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar espacio'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Respaldo').last);
      await tester.pumpAndSettle();
      expect(shortcuts.available.last, isFalse);
    });
  });

  group('first movement', () {
    testWidgets('is celebrated once and the card goes away by itself', (
      tester,
    ) async {
      await render(
        tester,
        repository: QuickFinance(),
        repo: ScriptedMovements([]),
      );
      await quickSave(tester, settle: false);
      expect(find.text('¡Tu primer movimiento!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('¡Tu primer movimiento!'), findsNothing);
    });

    testWidgets('an opening balance does not count as a movement', (
      tester,
    ) async {
      await render(
        tester,
        repository: QuickFinance(),
        repo: ScriptedMovements([record(kind: 'opening_balance')]),
      );
      await quickSave(tester, settle: false);
      expect(find.text('¡Tu primer movimiento!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('is not celebrated when there is history', (tester) async {
      await render(tester, repository: QuickFinance());
      await quickSave(tester, settle: false);
      expect(movements.saves, hasLength(1));
      expect(find.text('¡Tu primer movimiento!'), findsNothing);
      // En su lugar, la palomita y qué se guardó.
      expect(find.byType(DrawnCheck), findsOneWidget);
      expect(find.textContaining('Gasto de L 5.00 en'), findsOneWidget);
      await tester.pumpAndSettle();
    });
  });

  group('what was just saved', () {
    /// Seis días seguidos hasta ayer: el de hoy completa la semana.
    void sixDays() => SharedPreferences.setMockInitialValues({
      'pisto.achievement-days': [
        for (var day = 4; day <= 9; day++)
          Achievements.dayKey(DateTime(2026, 10, day)),
      ],
    });

    final week = find.text('¡Una semana seguida!');

    Future<void> another(WidgetTester tester, String amount) async {
      await fillMovement(tester, amount: amount);
      await tester.tap(find.text('Y otro'));
      await tester.pumpAndSettle();
    }

    testWidgets('can be undone from the notice', (tester) async {
      await render(tester, repository: QuickFinance());
      await quickSave(tester);
      final before = movements.filters.length;
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(movements.cancellations, 1);
      expect(find.text('Movimiento anulado'), findsOneWidget);
      expect(movements.filters.length, greaterThan(before));
    });

    testWidgets('with "Y otro" is told, and counts, when leaving', (
      tester,
    ) async {
      sixDays();
      await render(tester, repository: QuickFinance());
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      await another(tester, '5');
      expect(week, findsNothing);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('Gasto de L 5.00 en'), findsOneWidget);
      expect(week, findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
    });

    testWidgets('also when going on to "Varios"', (tester) async {
      sixDays();
      await render(tester, repository: QuickFinance());
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      await another(tester, '5');
      await tester.tap(find.byTooltip('Anotar varios'));
      await tester.pumpAndSettle();
      expect(find.byType(BatchAddSheet), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('Gasto de L 5.00 en'), findsOneWidget);
      expect(week, findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
    });

    for (final from in ['Billetera', 'Movimientos']) {
      testWidgets('"Repetir" from $from counts too', (tester) async {
        sixDays();
        await render(tester, repository: QuickFinance());
        if (from == 'Movimientos') await go(tester, from);
        await tester.tap(find.text('Almuerzo').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Repetir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar gasto'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(movements.saves, hasLength(1));
        expect(find.text('Deshacer'), findsOneWidget);
        expect(week, findsOneWidget);
        await tester.pump(const Duration(seconds: 8));
        await tester.pumpAndSettle();
      });
    }
  });
}
