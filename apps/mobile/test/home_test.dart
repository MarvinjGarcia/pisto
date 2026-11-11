import 'dart:async';

import 'package:flutter/material.dart';
// `fail` de flutter_test taparía el campo heredado de FakeFinance.
import 'package:flutter_test/flutter_test.dart' hide fail;
import 'package:money_manager/core/charts/daily_bars.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/movements/movements_preset.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movements_test.dart' show record;
import 'quick_add_test.dart' show ScriptedMovements;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeFinance;

Account account(
  String id,
  String name,
  String currency,
  int balance, {
  bool included = true,
  bool archived = false,
  String kind = 'other',
}) => Account(
  id: id,
  name: name,
  currency: currency,
  balance: BigInt.from(balance),
  included: included,
  archived: archived,
  kind: kind,
);

class HomeFinance extends FakeFinance {
  HomeFinance([List<Account>? custom]) : custom = custom ?? _defaults;
  final List<Account> custom;
  static final _defaults = [
    account('cash', 'Efectivo', 'HNL', 10000),
    account('bank', 'Banco', 'HNL', 250000),
    account('apart', 'Ahorro aparte', 'HNL', 99900, included: false),
    account('old', 'Cuenta vieja', 'HNL', 5000, archived: true),
    account('usd', 'Dólares', 'USD', 120000),
  ];
  @override
  Future<List<Account>> accounts(String id) async {
    calls.add(id);
    if (fail) throw Exception('API no disponible');
    return custom;
  }
}

const owner = Workspace(
  id: 'one',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);

class PartialStatistics extends FakeStatistics {
  bool failDaily = false, failMonth = false;
  @override
  Future<Statistics> statistics(String workspace, Map<String, String> filters) {
    if ((failDaily && filters['granularity'] == 'day') ||
        (failMonth && filters['granularity'] == 'month')) {
      throw Exception('Unavailable');
    }
    return super.statistics(workspace, filters);
  }
}

void main() {
  late FakeStatistics statistics;
  late MemoryUsageStore usage;
  late PrivacyController privacy;
  final presets = <MovementsPreset>[];
  var seeAll = 0, openAccounts = 0;

  Future<void> render(
    WidgetTester tester, {
    FakeFinance? finance,
    FakeStatistics? stats,
    bool withStatistics = true,
    bool withMovements = false,
    Workspace workspace = owner,
    String? key,
  }) async {
    tester.view.physicalSize = const Size(900, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            PrivacyScope(controller: privacy, child: child!),
        home: Scaffold(
          body: HomeScreen(
            key: key == null ? null : ValueKey(key),
            workspace: workspace,
            finance: finance ?? HomeFinance(),
            statistics: withStatistics ? (stats ?? statistics) : null,
            movements: withMovements
                ? ScriptedMovements([record(), record(kind: 'income')])
                : null,
            greeting: 'Marvin',
            onOpenMovements: () => seeAll++,
            onOpenAccounts: () => openAccounts++,
            onOpenPreset: presets.add,
            clock: () => DateTime(2026, 10, 10, 15),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    statistics = FakeStatistics();
    usage = MemoryUsageStore();
    privacy = PrivacyController(usage);
    presets.clear();
    seeAll = 0;
    openAccounts = 0;
  });

  testWidgets(
    'shows the total of the included accounts and how it moved in 30 days',
    (tester) async {
      await render(tester);
      expect(find.text('Buenas tardes, Marvin'), findsOneWidget);
      // El espacio ya se ve en el selector del encabezado: no se repite bajo el saludo.
      expect(find.text('Personal'), findsNothing);
      expect(find.text('Saldo total'), findsOneWidget);
      // 100.00 + 2,500.00 + 50.00 de una cuenta archivada; la cuenta «aparte» no suma.
      expect(find.text('L 2,650.00'), findsOneWidget);
      expect(find.text('↑ L 1,450.00'), findsOneWidget);
      expect(find.text('en 30 días'), findsOneWidget);
      expect(statistics.balanceRequests.single, {
        'from': '2026-09-11',
        'to': '2026-10-10',
        'granularity': 'day',
      });
    },
  );

  testWidgets('the account summary shows up to three active accounts', (
    tester,
  ) async {
    await render(tester);
    for (final name in ['Efectivo', 'Banco', 'Ahorro aparte']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Dólares'), findsNothing);
    expect(find.text('Cuenta vieja'), findsNothing);
    await tester.tap(find.text('Ver todas'));
    expect(openAccounts, 1);
  });

  testWidgets(
    'this month compares income, expenses and net with the previous period',
    (tester) async {
      await render(tester);
      final month = statistics.requests.firstWhere(
        (r) => r['granularity'] == 'month',
      );
      expect(month['from'], '2026-10-01');
      expect(month['to'], '2026-10-10');
      expect(month['compare'], 'previous');
      expect(find.text('Este mes'), findsWidgets);
      // El neto del mes se llama como en Estadísticas, no «Balance» (que se
      // confundía con el «Saldo total» de arriba).
      expect(find.text('Neto'), findsOneWidget);
      expect(find.text('Balance'), findsNothing);
      expect(find.text('L 9,007,199,254,740,991.01'), findsOneWidget);
    },
  );

  testWidgets('the compact spending preview still loads the 30-day series', (
    tester,
  ) async {
    await render(tester);
    final days = statistics.requests.firstWhere(
      (r) => r['granularity'] == 'day',
    );
    expect(days['from'], '2026-09-11');
    expect(days.containsKey('compare'), isFalse);
    expect(find.text('Tus gastos'), findsOneWidget);
    expect(find.text('Comida'), findsOneWidget);
    expect(find.text('Por día'), findsNothing);
    expect(find.text('L 12.50 en gastos'), findsNothing);
  });

  testWidgets(
    'switching currency shows that currency everywhere without refetching',
    (tester) async {
      statistics.two = true;
      await render(tester);
      final requests = statistics.requests.length;
      expect(find.text('L 2,650.00'), findsOneWidget);
      await tester.tap(find.byTooltip('Cambiar moneda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('USD'));
      await tester.pumpAndSettle();
      expect(find.text(r'$1,200.00'), findsWidgets);
      expect(find.text('L 2,650.00'), findsNothing);
      expect(find.text(r'$25.00'), findsWidgets);
      expect(statistics.requests.length, requests);
    },
  );

  testWidgets(
    'hiding balances masks every amount and the choice is remembered',
    (tester) async {
      await render(tester, withMovements: true);
      expect(find.text('L 2,650.00'), findsOneWidget);
      await tester.tap(find.byTooltip('Ocultar saldos'));
      await tester.pumpAndSettle();
      expect(find.text('L 2,650.00'), findsNothing);
      expect(find.text('L 12.50 en gastos'), findsNothing);
      expect(find.text('L 9,007,199,254,740,991.01'), findsNothing);
      expect(find.text('Efectivo'), findsOneWidget);
      expect(find.text('••••'), findsWidgets);
      expect(find.text('−L 12.50'), findsNothing);
      expect(await usage.hideBalances(), isTrue);
      // Al volver a abrir la app (otro controlador, el mismo almacén) sigue oculto.
      privacy = PrivacyController(usage);
      await privacy.load();
      await render(tester, key: 'again');
      expect(find.byTooltip('Mostrar saldos'), findsOneWidget);
      expect(find.text('L 2,650.00'), findsNothing);
      await tester.tap(find.byTooltip('Mostrar saldos'));
      await tester.pumpAndSettle();
      expect(find.text('L 2,650.00'), findsOneWidget);
      expect(await usage.hideBalances(), isFalse);
    },
  );

  testWidgets('one failing chart keeps the balances and offers to retry', (
    tester,
  ) async {
    statistics.failBalance = true;
    await render(tester);
    expect(find.text('L 2,650.00'), findsOneWidget);
    expect(find.text('No pudimos cargar todas las gráficas.'), findsOneWidget);
    expect(find.textContaining('private error'), findsNothing);
    expect(find.textContaining('en 30 días'), findsNothing);
    statistics.failBalance = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
    expect(find.text('↑ L 1,450.00'), findsOneWidget);
    expect(find.text('en 30 días'), findsOneWidget);
  });

  testWidgets('daily failure keeps the category preview available', (
    tester,
  ) async {
    final stats = PartialStatistics()..failDaily = true;
    await render(tester, stats: stats);
    expect(find.text('Comida'), findsOneWidget);
    expect(find.text('No pudimos cargar todas las gráficas.'), findsOneWidget);
    expect(find.text('No hay gastos en los últimos 30 días.'), findsNothing);
    stats.failDaily = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
  });

  testWidgets('monthly failure keeps the daily view available', (tester) async {
    await render(tester, stats: PartialStatistics()..failMonth = true);
    expect(find.text('L 12.50 en gastos'), findsOneWidget);
    expect(find.byType(DailyBars), findsOneWidget);
    expect(find.text('Por categoría'), findsNothing);
    expect(find.text('No hay gastos por categoría este mes.'), findsNothing);
  });

  testWidgets(
    'without a statistics module it still shows balances and accounts',
    (tester) async {
      await render(tester, withStatistics: false);
      expect(find.text('L 2,650.00'), findsOneWidget);
      expect(find.text('Este mes'), findsNothing);
      expect(find.text('Gasto diario'), findsNothing);
      expect(find.text('Cuentas'), findsOneWidget);
    },
  );

  testWidgets('a failure loading accounts is generic and can be retried', (
    tester,
  ) async {
    final finance = HomeFinance()..fail = true;
    await render(tester, finance: finance);
    expect(find.textContaining('No pudimos cargar los saldos'), findsOneWidget);
    expect(find.textContaining('API no disponible'), findsNothing);
    finance.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('L 2,650.00'), findsOneWidget);
  });

  testWidgets('tapping a category opens Movimientos for the month', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.text('Comida'));
    await tester.pumpAndSettle();
    final preset = presets.single;
    expect(preset.kind, 'expense');
    expect(preset.categoryId, 'food');
    expect(preset.from, DateTime(2026, 10));
    expect(preset.to, DateTime(2026, 10, 10));
  });

  testWidgets('latest movements link to the full list', (tester) async {
    await render(tester, withMovements: true);
    expect(find.text('Últimos movimientos'), findsOneWidget);
    expect(find.text('Almuerzo'), findsNWidgets(2));
    await tester.tap(find.text('Ver todos'));
    expect(seeAll, 1);
  });

  testWidgets('a workspace without accounts invites to create one', (
    tester,
  ) async {
    await render(tester, finance: HomeFinance(const []));
    expect(find.text('Aún no tienes cuentas en este espacio.'), findsOneWidget);
    expect(find.textContaining('Crea tu primera cuenta'), findsOneWidget);
    await tester.tap(find.text('Ir a Cuentas'));
    expect(openAccounts, 1);
    expect(find.text('Saldo total'), findsNothing);
  });

  testWidgets('nothing overflows with the font at 200 %', (tester) async {
    statistics.two = true;
    tester.view.physicalSize = const Size(390, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => PrivacyScope(
          controller: privacy,
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
        ),
        home: Scaffold(
          body: HomeScreen(
            workspace: owner,
            finance: HomeFinance(),
            statistics: statistics,
            movements: ScriptedMovements([record()]),
            greeting: 'Marvin',
            clock: () => DateTime(2026, 10, 10, 15),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Saldo total'), findsOneWidget);
  });

  testWidgets('viewers are told it is read-only', (tester) async {
    await render(
      tester,
      workspace: const Workspace(
        id: 'one',
        name: 'Personal',
        currency: 'HNL',
        role: 'viewer',
      ),
    );
    expect(find.text('Solo lectura'), findsOneWidget);
  });

  group('motion', () {
    /// Abre Inicio sin esperar a que termine ninguna animación.
    Future<void> open(
      WidgetTester tester, {
      FakeFinance? finance,
      bool still = false,
    }) async {
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => PrivacyScope(
            controller: privacy,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still),
              child: child!,
            ),
          ),
          home: Scaffold(
            body: HomeScreen(
              workspace: owner,
              finance: finance ?? HomeFinance(),
              statistics: statistics,
              greeting: 'Marvin',
              clock: () => DateTime(2026, 10, 10, 15),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the shape of the screen while the balances load', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final pending = Completer<List<Account>>();
      await open(tester, finance: FakeFinance()..pending['one'] = pending);
      await tester.pump();
      expect(find.byType(Skeleton), findsWidgets);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel('Cargando tu resumen…'), findsOneWidget);
      expect(find.text('Saldo total'), findsNothing);
      pending.complete([account('cash', 'Efectivo', 'HNL', 10000)]);
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
      expect(find.text('Saldo total'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the balance counts up, but is always announced complete', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.text('L 2,650.00'),
        findsNothing,
        reason: 'aún está contando',
      );
      expect(
        find.bySemanticsLabel(RegExp(r'Saldo total L 2,650\.00')),
        findsOneWidget,
        reason: 'el lector de pantalla oye solo el valor final',
      );
      await tester.pumpAndSettle();
      expect(find.text('L 2,650.00'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('with reduced motion the balance is already final', (
      tester,
    ) async {
      await open(tester, still: true);
      await tester.pump();
      expect(find.text('L 2,650.00'), findsOneWidget);
    });

    testWidgets('a hidden balance has nothing to count', (tester) async {
      privacy.setHideTotals(true);
      await open(tester);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('L ••••••'), findsOneWidget);
    });

    testWidgets('a refresh does not replay the entrance or the count', (
      tester,
    ) async {
      final refresh = _Signal();
      final finance = HomeFinance();
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              PrivacyScope(controller: privacy, child: child!),
          home: Scaffold(
            body: HomeScreen(
              workspace: owner,
              finance: finance,
              statistics: statistics,
              clock: () => DateTime(2026, 10, 10, 15),
              refresh: refresh,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final loads = finance.calls.length;
      refresh.fire();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(finance.calls.length, loads + 1);
      expect(
        find.text('L 2,650.00'),
        findsOneWidget,
        reason: 'no vuelve a contar',
      );
      expect(find.byType(Skeleton), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('a failed refresh keeps the last balances on screen', (
      tester,
    ) async {
      final refresh = _Signal();
      final finance = HomeFinance();
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              PrivacyScope(controller: privacy, child: child!),
          home: Scaffold(
            body: HomeScreen(
              workspace: owner,
              finance: finance,
              statistics: statistics,
              clock: () => DateTime(2026, 10, 10, 15),
              refresh: refresh,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      finance.fail = true;
      refresh.fire();
      await tester.pumpAndSettle();
      expect(find.text('L 2,650.00'), findsOneWidget);
      expect(find.textContaining('No pudimos cargar'), findsNothing);
    });
  });
}

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}
