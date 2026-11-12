import 'dart:async';

import 'package:flutter/material.dart';
// `fail` de flutter_test taparía el campo heredado de FakeFinance.
import 'package:flutter_test/flutter_test.dart' hide fail;
import 'package:money_manager/core/charts/pace_chart.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movements_test.dart' show record;
import 'quick_add_test.dart' show ScriptedMovements;
import 'statistics_test.dart' show FakeStatistics, reportJson;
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

/// Falla las peticiones de uno de los dos meses que pide Inicio: el actual
/// (desde el 1 de octubre) o el anterior (desde el 1 de septiembre).
class PartialStatistics extends FakeStatistics {
  bool failMonth = false, failPrevious = false;
  @override
  Future<Statistics> statistics(String workspace, Map<String, String> filters) {
    final from = filters['from'];
    if ((failMonth && from == '2026-10-01') ||
        (failPrevious && from == '2026-09-01')) {
      throw Exception('Unavailable');
    }
    return super.statistics(workspace, filters);
  }
}

/// Gasto por día de octubre y septiembre (día del mes → importe en centavos).
class PaceStatistics extends FakeStatistics {
  PaceStatistics({this.october = const {}, this.september = const {}});
  final Map<int, int> october, september;
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final data = reportJson(filters);
    final from = DateTime.parse(filters['from']!);
    final days = from.month == 10 ? october : september;
    String two(int value) => value.toString().padLeft(2, '0');
    data['series'] = [
      for (final entry in days.entries)
        {
          'period': '${from.year}-${two(from.month)}-${two(entry.key)}',
          'currency': 'HNL',
          'income': '0',
          'expense': '${entry.value}',
          'net': '-${entry.value}',
        },
    ];
    return Statistics(data);
  }
}

void main() {
  late FakeStatistics statistics;
  late MemoryUsageStore usage;
  late PrivacyController privacy;
  var seeAll = 0, openAccounts = 0, openStatistics = 0;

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
            onOpenMovements: () => seeAll++,
            onOpenAccounts: () => openAccounts++,
            onOpenStatistics: () => openStatistics++,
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
    seeAll = 0;
    openAccounts = 0;
    openStatistics = 0;
  });

  testWidgets('leads with the total of the included accounts', (tester) async {
    await render(tester);
    expect(find.text('Saldo total'), findsOneWidget);
    // 100.00 + 2,500.00 + 50.00 de una cuenta archivada; la cuenta «aparte» no suma.
    expect(find.text('L 2,650.00'), findsOneWidget);
    // Sin saludo y sin gráfica propia: el mes cuenta cómo va el dinero.
    expect(find.textContaining('Buenas'), findsNothing);
    expect(find.text('Personal'), findsNothing);
    expect(find.textContaining('en 30 días'), findsNothing);
    expect(statistics.balanceRequests, isEmpty);
  });

  testWidgets('the accounts moved to Cuentas, one tap from the balance', (
    tester,
  ) async {
    await render(tester);
    for (final name in ['Efectivo', 'Banco', 'Ahorro aparte']) {
      expect(find.text(name), findsNothing);
    }
    expect(find.text('Cuentas'), findsNothing);
    await tester.tap(find.text('Saldo total'));
    expect(openAccounts, 1);
    await tester.tap(find.text('L 2,650.00'));
    expect(openAccounts, 2);
  });

  testWidgets('asks for the daily spending of this month and the last one', (
    tester,
  ) async {
    await render(tester);
    expect(statistics.requests, hasLength(2));
    expect(statistics.requests, containsAll([
      {'from': '2026-10-01', 'to': '2026-10-10', 'granularity': 'day'},
      {'from': '2026-09-01', 'to': '2026-09-30', 'granularity': 'day'},
    ]));
  });

  testWidgets('the month shows the net with its income and expenses', (
    tester,
  ) async {
    await render(tester);
    expect(find.text('Balance de octubre'), findsOneWidget);
    expect(find.text('+L 9,007,199,254,740,978.51'), findsOneWidget);
    expect(find.text('Ingresos L 9,007,199,254,740,991.01'), findsOneWidget);
    expect(find.text('Gastos L 12.50'), findsOneWidget);
    // Ya no son tres cifras grandes con su «Neto» y «Este mes» aparte.
    expect(find.text('Neto'), findsNothing);
    expect(find.text('Este mes'), findsNothing);
  });

  group('the pace of the month', () {
    testWidgets('compares the same days of the previous month', (tester) async {
      await render(
        tester,
        stats: PaceStatistics(
          october: {3: 800000, 5: 33700},
          september: {3: 800000, 8: 247700, 20: 10000},
        ),
      );
      final chart = tester.widget<PaceChart>(find.byType(PaceChart));
      expect(chart.days, 31);
      expect(chart.current, hasLength(10));
      expect(chart.current.last, BigInt.from(833700));
      expect(chart.previous, hasLength(30));
      expect(chart.previous!.last, BigInt.from(1057700));
      // Hasta el 10 de septiembre llevaba 10,477.00: este mes, 8,337.00.
      expect(
        find.text('↓ L 2,140.00 menos que septiembre a esta altura'),
        findsOneWidget,
      );
      expect(find.text('Octubre'), findsOneWidget);
      expect(find.text('Septiembre'), findsOneWidget);
    });

    testWidgets('says so when this month is ahead of the last one', (
      tester,
    ) async {
      await render(
        tester,
        stats: PaceStatistics(
          october: {3: 900000},
          september: {3: 800000},
        ),
      );
      expect(
        find.text('↑ L 1,000.00 más que septiembre a esta altura'),
        findsOneWidget,
      );
    });

    testWidgets('says so when both months are level', (tester) async {
      // La respuesta de prueba por omisión gasta lo mismo en los dos meses.
      await render(tester);
      expect(
        find.text('Igual que septiembre a esta altura'),
        findsOneWidget,
      );
    });

    testWidgets('without spending last month there is nothing to compare', (
      tester,
    ) async {
      await render(
        tester,
        stats: PaceStatistics(october: {3: 500000}),
      );
      expect(tester.widget<PaceChart>(find.byType(PaceChart)).previous, isNull);
      expect(find.text('Octubre'), findsOneWidget);
      expect(find.text('Septiembre'), findsNothing);
      expect(find.textContaining('a esta altura'), findsNothing);
    });

    testWidgets('without any spending it says so instead of a flat chart', (
      tester,
    ) async {
      await render(tester, stats: PaceStatistics());
      expect(find.byType(PaceChart), findsNothing);
      expect(find.text('Aún no hay gastos este mes.'), findsOneWidget);
    });

    testWidgets('tapping the chart opens Estadísticas', (tester) async {
      await render(tester);
      await tester.tap(find.byType(PaceChart));
      expect(openStatistics, 1);
    });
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
      // El saldo grande separa el símbolo de la cifra.
      expect(find.text(r'$ 1,200.00'), findsOneWidget);
      expect(find.text('L 2,650.00'), findsNothing);
      expect(find.text(r'+$475.00'), findsOneWidget);
      expect(find.text(r'Gastos $25.00'), findsOneWidget);
      expect(statistics.requests.length, requests);
    },
  );

  testWidgets('with one currency there is no selector, the symbol says it', (
    tester,
  ) async {
    await render(
      tester,
      finance: HomeFinance([account('cash', 'Efectivo', 'HNL', 10000)]),
    );
    expect(find.byTooltip('Cambiar moneda'), findsNothing);
    expect(find.text('HNL'), findsNothing);
  });

  testWidgets(
    'hiding balances masks every amount and the choice is remembered',
    (tester) async {
      await render(tester, withMovements: true);
      expect(find.text('L 2,650.00'), findsOneWidget);
      await tester.tap(find.byTooltip('Ocultar saldos'));
      await tester.pumpAndSettle();
      expect(find.text('L 2,650.00'), findsNothing);
      expect(find.text('Gastos L 12.50'), findsNothing);
      expect(find.text('Ingresos L 9,007,199,254,740,991.01'), findsNothing);
      expect(find.text('+L 9,007,199,254,740,978.51'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(find.text('−L 12.50'), findsNothing);
      // La comparación no dice cuánto, pero sí con qué se compara.
      expect(
        find.text('Comparado con septiembre a esta altura'),
        findsOneWidget,
      );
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

  testWidgets('without last month the chart still shows this one and retries', (
    tester,
  ) async {
    final stats = PartialStatistics()..failPrevious = true;
    await render(tester, stats: stats);
    expect(find.text('L 2,650.00'), findsOneWidget);
    expect(find.text('No pudimos cargar todas las gráficas.'), findsOneWidget);
    expect(find.textContaining('private error'), findsNothing);
    expect(find.text('Balance de octubre'), findsOneWidget);
    expect(find.byType(PaceChart), findsOneWidget);
    expect(find.text('Septiembre'), findsNothing);
    expect(find.textContaining('a esta altura'), findsNothing);
    stats.failPrevious = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
    expect(find.text('Septiembre'), findsOneWidget);
  });

  testWidgets('without this month the balance stays and can be retried', (
    tester,
  ) async {
    final stats = PartialStatistics()..failMonth = true;
    await render(tester, stats: stats);
    expect(find.text('L 2,650.00'), findsOneWidget);
    expect(find.text('No pudimos cargar todas las gráficas.'), findsOneWidget);
    expect(find.text('Balance de octubre'), findsNothing);
    stats.failMonth = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
    expect(find.text('Balance de octubre'), findsOneWidget);
  });

  testWidgets(
    'without a statistics module it still shows the balance',
    (tester) async {
      await render(tester, withStatistics: false);
      expect(find.text('L 2,650.00'), findsOneWidget);
      expect(find.textContaining('Balance de'), findsNothing);
      expect(find.byType(PaceChart), findsNothing);
      expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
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

  testWidgets('latest movements link to the full list', (tester) async {
    await render(tester, withMovements: true);
    expect(find.text('Últimos movimientos'), findsOneWidget);
    expect(find.text('Almuerzo'), findsNWidgets(2));
    // Cada fila dice qué fue y de qué categoría; la cuenta se ve al abrirla.
    expect(find.text('Comida'), findsNWidgets(2));
    expect(find.text('Efectivo'), findsNothing);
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
