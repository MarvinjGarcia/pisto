import 'dart:async';

import 'package:flutter/material.dart';
// `fail` de flutter_test taparía el campo heredado de FakeFinance.
import 'package:flutter_test/flutter_test.dart' hide fail;
import 'package:money_manager/features/home/home_spend_bar.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/home/home_balance.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movements_test.dart' show record;
import 'quick_add_test.dart' show ScriptedMovements;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeFinance;

import 'package:money_manager/core/widgets/pisto_loader.dart';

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
  bool failMonth = false;
  @override
  Future<Statistics> statistics(String workspace, Map<String, String> filters) {
    final from = filters['from'];
    if (failMonth && from == '2026-10-01') {
      throw Exception('Unavailable');
    }
    return super.statistics(workspace, filters);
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

  testWidgets('the open accounts are stacked as a wallet, the richest first', (
    tester,
  ) async {
    await render(tester);
    for (final name in ['Efectivo', 'Banco', 'Ahorro aparte', 'Dólares']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Cuenta vieja'), findsNothing);
    // Delante va la cuenta con más saldo en lempiras, entera y con su saldo.
    expect(find.text('Saldo actual'), findsOneWidget);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Efectivo'), lessThan(top('Banco')));
    await tester.tap(find.text('Saldo total'));
    expect(openAccounts, 1);
    await tester.tap(find.text('L 2,650.00'));
    expect(openAccounts, 2);
    // Tocar una de atrás la trae al frente, sin salir de Inicio.
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(openAccounts, 2);
    expect(top('Banco'), lessThan(top('Efectivo')));
    // La de delante abre Cuentas.
    await tester.tap(find.text('Saldo actual'));
    expect(openAccounts, 3);
  });

  testWidgets('loads only the current month summary for the ring', (
    tester,
  ) async {
    await render(tester);
    expect(statistics.requests, hasLength(1));
    expect(
      statistics.requests,
      containsAll([
        {'from': '2026-10-01', 'to': '2026-10-10', 'granularity': 'month'},
      ]),
    );
  });

  testWidgets(
    'the month shows income, expenses and the category distribution',
    (tester) async {
      await render(tester);
      expect(find.text('Tu mes de un vistazo'), findsOneWidget);
      expect(find.text('L 9,007,199,254,740,991.01'), findsOneWidget);
      expect(find.text('Ingresos'), findsOneWidget);
      expect(find.text('Gastos'), findsOneWidget);
      expect(find.text('L 12.50'), findsWidgets);
      // Ya no son tres cifras grandes con su «Neto» y «Este mes» aparte.
      expect(find.text('Neto'), findsNothing);
      expect(find.text('Este mes'), findsNothing);
    },
  );

  group('the spending bar', () {
    testWidgets('groups category spending and toggles the selected legend', (
      tester,
    ) async {
      await render(tester);
      final ring = tester.widget<HomeSpendBar>(find.byType(HomeSpendBar));
      expect(ring.groups.single.label, 'Comida');
      expect(ring.groups.single.amount, BigInt.from(1250));
      await tester.tap(
        find
            .descendant(
              of: find.byType(HomeSpendBar),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Comida · 100.0 % del gasto mensual'), findsOneWidget);
      await tester.tap(
        find
            .descendant(
              of: find.byType(HomeSpendBar),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Distribución de tus gastos del mes'), findsOneWidget);
    });

    testWidgets('without spending it shows an empty state', (tester) async {
      final stats = FakeStatistics()..empty = true;
      await render(tester, stats: stats);
      expect(find.byType(HomeSpendBar), findsNothing);
      expect(find.text('Aún no hay gastos este mes.'), findsOneWidget);
    });

    testWidgets('the analysis link opens Estadísticas', (tester) async {
      await render(tester);
      await tester.tap(find.text('Ver análisis'));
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
      expect(find.text(r'$500.00'), findsOneWidget);
      expect(find.text(r'$25.00'), findsWidgets);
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
    expect(
      find.descendant(of: find.byType(HomeBalance), matching: find.text('HNL')),
      findsNothing,
    );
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
      expect(find.text('Importes ocultos'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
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

  testWidgets('without this month the balance stays and can be retried', (
    tester,
  ) async {
    final stats = PartialStatistics()..failMonth = true;
    await render(tester, stats: stats);
    expect(find.text('L 2,650.00'), findsOneWidget);
    expect(find.text('No pudimos cargar todas las gráficas.'), findsOneWidget);
    expect(find.text('Tu mes de un vistazo'), findsNothing);
    stats.failMonth = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
    expect(find.text('Tu mes de un vistazo'), findsOneWidget);
  });

  testWidgets('without a statistics module it still shows the balance', (
    tester,
  ) async {
    await render(tester, withStatistics: false);
    expect(find.text('L 2,650.00'), findsOneWidget);
    expect(find.textContaining('Balance de'), findsNothing);
    expect(find.byType(HomeSpendBar), findsNothing);
    expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
  });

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
    expect(find.text('Comida'), findsWidgets);
    expect(find.textContaining('Efectivo'), findsWidgets);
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
      expect(find.byType(PistoLoader), findsNothing);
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
      // Oculto, el saldo es la máscara sola, como cualquier importe oculto.
      expect(find.text('••••'), findsWidgets);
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
