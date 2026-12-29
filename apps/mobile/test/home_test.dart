import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
// `fail` de flutter_test taparía el campo heredado de FakeFinance.
import 'package:flutter_test/flutter_test.dart' hide fail;
import 'package:money_manager/core/brand/boot_curtain.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/core/motion/staggered_entry.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/home/home_balance.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/home/home_wallet.dart';
import 'package:money_manager/core/format.dart';
import 'package:money_manager/core/widgets/money_text.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
    expect(find.text('Tienes en total'), findsOneWidget);
    // 100.00 + 2,500.00 + 50.00 de una cuenta archivada; la cuenta «aparte» no suma.
    expect(find.text('L 2,650.00'), findsOneWidget);
    // Sin saludo y sin gráfica propia: el mes cuenta cómo va el dinero.
    expect(find.textContaining('Buenas'), findsNothing);
    expect(find.text('Personal'), findsNothing);
    expect(find.textContaining('en 30 días'), findsNothing);
    expect(statistics.balanceRequests, isEmpty);
    // Grande (42, w800) y sin flecha: el ojo vive en la barra de arriba.
    final total = tester.widget<MoneyText>(
      find.descendant(
        of: find.byType(HomeBalance),
        matching: find.byType(MoneyText),
      ),
    );
    expect(total.size, 42);
    expect(total.weight, FontWeight.w800);
    expect(
      find.descendant(
        of: find.byType(HomeBalance),
        matching: find.byIcon(LucideIcons.chevronRight),
      ),
      findsNothing,
    );
    expect(find.byTooltip('Ocultar saldos'), findsNothing);
  });

  testWidgets('the open accounts are stacked as a wallet, the richest first', (
    tester,
  ) async {
    await render(tester);
    for (final name in ['Efectivo', 'Banco', 'Ahorro aparte', 'Dólares']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Cuenta vieja'), findsNothing);
    // Delante va la cuenta con más saldo en lempiras, entera y con su saldo;
    // detrás asoman las otras tres: cuatro tarjetas a la vista.
    expect(find.text('Saldo disponible'), findsOneWidget);
    expect(find.byKey(homeWalletFrontKey('bank')), findsOneWidget);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Efectivo'), lessThan(top('Banco')));
    await tester.tap(find.text('Tienes en total'));
    expect(openAccounts, 1);
    await tester.tap(find.text('L 2,650.00'));
    expect(openAccounts, 2);
    // Tocar una de atrás la trae al frente, sin salir de Inicio.
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(openAccounts, 2);
    expect(top('Banco'), lessThan(top('Efectivo')));
    expect(find.byKey(homeWalletFrontKey('cash')), findsOneWidget);
    // La de delante abre Cuentas.
    await tester.tap(find.text('Saldo disponible'));
    expect(openAccounts, 3);
  });

  /// La cuenta está justo encima: solo el lector de pantalla la oye en el título.
  Finder recentsOf(String name) =>
      find.bySemanticsLabel('Últimos movimientos de $name');

  group('swiping the front card', () {
    Finder front(String id) => find.byKey(homeWalletFrontKey(id));

    testWidgets('far to the left brings the next account, the deck cycles', (
      tester,
    ) async {
      await render(tester, withMovements: true);
      expect(recentsOf('Banco'), findsOneWidget);
      // El mazo sigue el orden de Cuentas: después de Banco va Ahorro aparte.
      await tester.drag(front('bank'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(front('apart'), findsOneWidget);
      expect(recentsOf('Ahorro aparte'), findsOneWidget);
      await tester.drag(front('apart'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      await tester.drag(front('usd'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      // Tras la última vuelve la primera.
      expect(front('cash'), findsOneWidget);
      expect(openAccounts, 0);
    });

    testWidgets('to the right brings the previous one', (tester) async {
      await render(tester);
      await tester.drag(front('bank'), const Offset(400, 0));
      await tester.pumpAndSettle();
      expect(front('cash'), findsOneWidget);
    });

    testWidgets('a short slow drag springs back; a quick flick changes', (
      tester,
    ) async {
      await render(tester);
      // Menos de un cuarto del ancho y despacio: la tarjeta vuelve a su sitio.
      final rest = tester.getTopLeft(front('bank'));
      final gesture = await tester.startGesture(
        tester.getCenter(front('bank')),
      );
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(front('bank'), findsOneWidget);
      expect(tester.getTopLeft(front('bank')), rest);
      // Un golpe rápido basta aunque sea corto.
      await tester.fling(front('bank'), const Offset(-80, 0), 1500);
      await tester.pumpAndSettle();
      expect(front('apart'), findsOneWidget);
    });

    testWidgets('screen readers get next and previous actions', (tester) async {
      final handle = tester.ensureSemantics();
      await render(tester);
      expect(
        tester.getSemantics(front('bank')),
        isSemantics(
          customActions: const [
            CustomSemanticsAction(label: 'Siguiente cuenta'),
            CustomSemanticsAction(label: 'Cuenta anterior'),
          ],
        ),
      );
      handle.dispose();
    });

    testWidgets('with a single account there is nothing to swipe', (
      tester,
    ) async {
      await render(
        tester,
        finance: HomeFinance([account('cash', 'Efectivo', 'HNL', 10000)]),
      );
      await tester.drag(front('cash'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(front('cash'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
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

  testWidgets('under the balance, what is left of the month', (tester) async {
    await render(tester);
    // 9,007,199,254,740,991.01 que entraron menos 12.50 que salieron.
    expect(
      find.text('Te quedan L 9,007,199,254,740,978.51 de octubre'),
      findsOneWidget,
    );
    // Es opaca: el adorno de la temporada pasa por detrás sin tapar las letras.
    final pill = tester.widget<Material>(
      find
          .ancestor(
            of: find.textContaining('Te quedan'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(pill.color!.a, 1);
    await tester.tap(find.textContaining('Te quedan'));
    expect(openStatistics, 1);
    // Con los saldos ocultos (el ojo de la barra de arriba) tampoco se dice
    // cuánto queda.
    privacy.setHideTotals(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Te quedan'), findsNothing);
  });

  testWidgets('the month section no longer lives in Inicio', (tester) async {
    await render(tester);
    // Solo la píldora de lo que queda; el resumen y su gráfica están en
    // Estadísticas.
    expect(find.text('Tu mes de un vistazo'), findsNothing);
    expect(find.text('Ver análisis'), findsNothing);
    expect(find.textContaining('Te quedan'), findsOneWidget);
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
      // Lo que queda del mes también va en dólares: 500.00 menos 25.00.
      expect(find.text(r'Te quedan $475.00 de octubre'), findsOneWidget);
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
      // El ojo está en la barra de arriba (la del armazón); aquí se usa su
      // controlador.
      privacy.setHideTotals(true);
      await tester.pumpAndSettle();
      expect(find.text('L 2,650.00'), findsNothing);
      expect(find.textContaining('Te quedan'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(find.text('−L 12.50'), findsNothing);
      expect(find.textContaining('L 25.00'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      expect(await usage.hideBalances(), isTrue);
      // Al volver a abrir la app (otro controlador, el mismo almacén) sigue oculto.
      privacy = PrivacyController(usage);
      await privacy.load();
      await render(tester, key: 'again');
      expect(privacy.hideTotals, isTrue);
      expect(find.text('L 2,650.00'), findsNothing);
      privacy.setHideTotals(false);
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
    expect(find.textContaining('Te quedan'), findsNothing);
    stats.failMonth = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar todas las gráficas.'), findsNothing);
    expect(find.textContaining('Te quedan'), findsOneWidget);
  });

  testWidgets('without a statistics module it still shows the balance', (
    tester,
  ) async {
    await render(tester, withStatistics: false);
    expect(find.text('L 2,650.00'), findsOneWidget);
    expect(find.textContaining('Balance de'), findsNothing);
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

  testWidgets('the latest movements are those of the front card', (
    tester,
  ) async {
    await render(tester, withMovements: true);
    expect(find.text('Últimos movimientos'), findsOneWidget);
    expect(recentsOf('Banco'), findsOneWidget);
    expect(find.textContaining('En Banco'), findsNothing);
    expect(find.text('Almuerzo'), findsNWidgets(2));
    // Cada fila dice de qué categoría y qué día; la cuenta ya la dice el título.
    expect(
      find.text('Comida · ${formatDay(DateTime(2026, 10, 9))}'),
      findsWidgets,
    );
    // Ya se ven los dos que hay: no se ofrece ver más.
    expect(find.textContaining('Ver los'), findsNothing);
    expect(seeAll, 0);
  });

  testWidgets('a workspace without accounts invites to create one', (
    tester,
  ) async {
    await render(tester, finance: HomeFinance(const []));
    expect(find.text('Aún no tienes cuentas en este espacio.'), findsOneWidget);
    expect(find.textContaining('Crea tu primera cuenta'), findsOneWidget);
    await tester.tap(find.text('Ir a Cuentas'));
    expect(openAccounts, 1);
    expect(find.text('Tienes en total'), findsNothing);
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
    expect(find.text('Tienes en total'), findsOneWidget);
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
      expect(find.text('Tienes en total'), findsNothing);
      pending.complete([account('cash', 'Efectivo', 'HNL', 10000)]);
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
      expect(find.text('Tienes en total'), findsOneWidget);
      handle.dispose();
    });

    /// Cuánto deja ver el fundido con que el contenido releva al esqueleto.
    double arrival(WidgetTester tester) => tester
        .widget<FadeTransition>(find.byKey(const ValueKey('home-arrival')))
        .opacity
        .value;

    /// Inicio esperando sus cuentas; al completarlas, cuadro a cuadro hasta que
    /// el esqueleto se va (lo que nace en ese cuadro aún no se ha movido).
    Future<void> arrive(WidgetTester tester, {bool still = false}) async {
      final pending = Completer<List<Account>>();
      await open(
        tester,
        finance: FakeFinance()..pending['one'] = pending,
        still: still,
      );
      await tester.pump();
      expect(find.byType(Skeleton), findsWidgets);
      expect(find.byKey(const ValueKey('home-arrival')), findsNothing);
      pending.complete([account('cash', 'Efectivo', 'HNL', 10000)]);
      for (var i = 0; i < 8; i++) {
        if (find.text('Tienes en total').evaluate().isNotEmpty) break;
        await tester.pump();
      }
      expect(find.text('Tienes en total'), findsOneWidget);
    }

    /// El esqueleto que se apaga encima del contenido, si aún está.
    final leaving = find.byKey(const ValueKey('home-skeleton-leaving'));

    testWidgets('the content fades in over the paper when it takes over', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await arrive(tester);
      expect(arrival(tester), 0, reason: 'no sustituye al esqueleto de golpe');
      // El esqueleto sigue ahí, entero, y se va apagando: los dos se funden.
      double skeleton() => tester.widget<FadeTransition>(leaving).opacity.value;
      expect(skeleton(), 1);
      expect(
        find.descendant(of: leaving, matching: find.byType(Skeleton)),
        findsWidgets,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(arrival(tester), inExclusiveRange(0, 1));
      expect(skeleton(), closeTo(1 - arrival(tester), .0001));
      // Mientras se va no estorba: ni se toca ni se lee.
      expect(find.bySemanticsLabel('Cargando tu resumen…'), findsNothing);
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .ancestor(of: leaving, matching: find.byType(IgnorePointer))
                  .first,
            )
            .ignoring,
        isTrue,
      );
      // A medio fundido el lector de pantalla ya lo tiene, y con la cifra final.
      expect(
        find.bySemanticsLabel(RegExp(r'Saldo total L 100\.00')),
        findsOneWidget,
      );
      // Un solo contenido, con sus entradas escalonadas de siempre.
      expect(find.byType(HomeBalance), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(HomeBalance),
          matching: find.byType(StaggeredEntry),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 160));
      expect(arrival(tester), 1, reason: 'corto: 240 ms');
      await tester.pump(const Duration(milliseconds: 20));
      expect(leaving, findsNothing);
      expect(find.byType(Skeleton), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('L 100.00'), findsWidgets);
      handle.dispose();
    });

    testWidgets('with reduced motion the content is simply there', (
      tester,
    ) async {
      await arrive(tester, still: true);
      expect(arrival(tester), 1);
      expect(find.byType(Skeleton), findsNothing);
      expect(find.text('L 100.00'), findsWidgets);
    });

    testWidgets(
      'under the boot curtain it does not fade: the curtain reveals',
      (tester) async {
        BootCurtain.holding.value = true;
        addTearDown(() => BootCurtain.holding.value = false);
        await arrive(tester);
        expect(arrival(tester), 1);
        expect(find.byType(Skeleton), findsNothing);
        // Lo que entra con movimiento sigue esperando a que se abra.
        final total = find.descendant(
          of: find.byType(HomeBalance),
          matching: find.text('L 100.00'),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(total, findsNothing, reason: 'la cifra espera para contar');
        BootCurtain.holding.value = false;
        await tester.pumpAndSettle();
        expect(arrival(tester), 1);
        expect(total, findsOneWidget);
      },
    );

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
      expect(arrival(tester), 1, reason: 'ni vuelve a fundirse');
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
