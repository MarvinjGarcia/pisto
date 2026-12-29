import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/response_snapshot.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/movements_preset.dart';
import 'package:money_manager/features/statistics/category_notes_sheet.dart';
import 'package:money_manager/core/charts/pace_chart.dart';
import 'package:money_manager/features/statistics/period_bars.dart';
import 'package:money_manager/features/statistics/ranked_row.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'home_test.dart' show account;
import 'statistics_ledger.dart';
import 'statistics_test.dart' show space;
import 'widget_test.dart' show FakeFinance;

class _Finance extends FakeFinance {
  _Finance(this.list, this.kinds);
  final List<Account> list;
  final List<Category> kinds;
  int catalogs = 0;
  @override
  Future<List<Account>> accounts(String id) async {
    catalogs++;
    return list;
  }

  @override
  Future<List<Category>> categories(String id) async => kinds;
}

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Estadísticas con un servidor de mentira que suma de verdad: las cifras que se
/// comprueban salen de los movimientos de cada prueba.
void main() {
  final december = DateTime(2026, 12), november = DateTime(2026, 11);
  final october = DateTime(2026, 10);
  DateTime dec(int day) => DateTime(2026, 12, day);
  DateTime nov(int day) => DateTime(2026, 11, day);
  DateTime oct(int day) => DateTime(2026, 10, day);

  late LedgerStatistics server;
  late _Finance finance;
  late _Signal refresh;
  late DateTime now;
  final opened = <MovementsPreset>[];
  var accounts = <Account>[];
  var categories = <Category>[];

  setUp(() {
    now = DateTime(2026, 12, 28, 15);
    refresh = _Signal();
    opened.clear();
    accounts = [account('bank', 'Promerica', 'HNL', 0)];
    categories = const [];
  });

  Future<void> open(
    WidgetTester tester,
    List<LedgerEntry> entries, {
    PrivacyController? privacy,
    String? initialAccount,
    void Function(LedgerStatistics server)? before,
  }) async {
    tester.view.physicalSize = const Size(430, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server = LedgerStatistics(entries);
    before?.call(server);
    finance = _Finance(accounts, categories);
    Widget screen = StatisticsScreen(
      workspace: space,
      finance: finance,
      repository: server,
      clock: () => now,
      refresh: refresh,
      initialAccount: initialAccount,
      onOpenMovements: opened.add,
    );
    if (privacy != null) {
      screen = PrivacyScope(controller: privacy, child: screen);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(body: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder said(String text) => find.text(text, findRichText: true);
  Finder bar(DateTime start) => find.byKey(periodBarKey(start));
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  RankedRow row(WidgetTester tester, String name) => tester
      .widgetList<RankedRow>(find.byType(RankedRow))
      .firstWhere((row) => row.name == name);
  List<String> rows(WidgetTester tester) => [
    for (final row in tester.widgetList<RankedRow>(find.byType(RankedRow)))
      '${row.name} ${row.amount} ${row.share}',
  ];

  group('compared with the period before', () {
    testWidgets('this month goes against the same days of the last one', (
      tester,
    ) async {
      await open(tester, [
        spent(nov(3), 10000),
        spent(nov(28), 5000),
        // Lo de después del 28 no cuenta «a estas alturas».
        spent(nov(29), 90000),
        // Ni lo de octubre, que antes sí entraba.
        spent(oct(31), 70000),
        spent(dec(3), 12000),
      ]);
      expect(said('L 30.00 menos que al 28 de noviembre'), findsOneWidget);
      final chart = tester.widget<PaceChart>(find.byType(PaceChart));
      expect(chart.current, hasLength(28));
      expect(chart.current.last, BigInt.from(12000));
      // La línea del anterior llega hasta donde acabó noviembre.
      expect(chart.previous, hasLength(30));
      expect(chart.previous![27], BigInt.from(15000));
      expect(chart.previous!.last, BigInt.from(105000));
      expect(chart.length, 31);
      // Bajo la gráfica, una muestra de la línea punteada y de quién es.
      final legend = find.text('noviembre');
      expect(legend, findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(of: legend, matching: find.byType(Row)).first,
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a past month goes whole against whole', (tester) async {
      await open(tester, [
        spent(oct(31), 70000),
        spent(nov(30), 90000),
        spent(dec(1), 100),
      ]);
      await tap(tester, bar(november));
      expect(said('L 200.00 más que en octubre'), findsOneWidget);
    });

    testWidgets('weeks and years have their own words', (tester) async {
      now = DateTime(2026, 12, 30, 9);
      await open(tester, [
        spent(dec(22), 1000),
        spent(dec(25), 8000),
        spent(dec(29), 3000),
        spent(DateTime(2025, 12, 31), 5000),
        spent(DateTime(2025, 6), 2000),
      ]);
      await tap(tester, find.text('Semana'));
      expect(
        said('L 20.00 más que la semana pasada a estas alturas'),
        findsOneWidget,
      );
      await tap(tester, find.text('Año'));
      expect(
        said('L 100.00 más que al 30 de diciembre de 2025'),
        findsOneWidget,
      );
    });

    testWidgets('good news is green and the rest is ink, never red', (
      tester,
    ) async {
      await open(tester, [
        spent(nov(3), 10000),
        earned(nov(3), 10000),
        spent(dec(3), 12000),
        earned(dec(3), 15000),
      ]);
      Color? color(String amount) {
        Color? found;
        for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
          text.text.visitChildren((span) {
            if (span is TextSpan && span.text == '$amount ') {
              found = span.style?.color;
            }
            return true;
          });
        }
        return found;
      }

      final ink = Theme.of(tester.element(find.text('Salió')))
          .colorScheme
          .onSurface;
      expect(color('L 20.00 más'), ink);
      await tap(tester, find.text('Entró'));
      expect(color('L 50.00 más'), PistoColors.light.income);
    });

    testWidgets('with nothing to compare it says so', (tester) async {
      await open(tester, [earned(nov(3), 100), spent(dec(3), 12000)]);
      expect(
        said('Sin gastos al 28 de noviembre para comparar'),
        findsOneWidget,
      );
      // Ni una línea plana en cero ni «nuevo» en cada categoría.
      expect(tester.widget<PaceChart>(find.byType(PaceChart)).previous, isNull);
      expect(row(tester, 'food').change, isNull);
    });

    testWidgets('if only the comparison fails, the figures are still there', (
      tester,
    ) async {
      await open(tester, [
        spent(nov(3), 100),
        spent(dec(3), 12000),
      ], before: (server) => server.failing = (f) => f['from'] == '2026-11-01');
      expect(find.text('L 120.00'), findsWidgets);
      expect(
        find.textContaining('noviembre', findRichText: true),
        findsNothing,
      );
      expect(find.text('Reintentar'), findsNothing);
    });

    testWidgets('the other two figures keep theirs under a long press', (
      tester,
    ) async {
      await open(tester, [
        earned(nov(3), 9000),
        earned(dec(3), 10000),
        spent(nov(4), 1000),
        spent(dec(4), 1000),
      ]);
      expect(said('Igual que al 28 de noviembre'), findsOneWidget);
      expect(
        find.byTooltip('L 10.00 más que al 28 de noviembre'),
        findsNWidgets(2),
      );
    });
  });

  group('the bars', () {
    final entries = [
      spent(DateTime(2026, 5, 4), 500),
      spent(oct(4), 30000, category: 'car'),
      spent(nov(4), 20000, category: 'home'),
      spent(dec(4), 10000),
    ];

    testWidgets('touching a month shows that month in the whole screen', (
      tester,
    ) async {
      await open(tester, entries);
      expect(rows(tester), ['food L 100.00 100 %']);
      await tap(tester, bar(october));
      expect(find.text('Octubre'), findsOneWidget);
      expect(rows(tester), ['car L 300.00 100 %']);
      final handle = tester.ensureSemantics();
      await tester.pump();
      expect(
        tester.getSemantics(bar(october)).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(tester.getSemantics(bar(october)).label, 'octubre: L 300.00');
      expect(
        tester.getSemantics(bar(december)).flagsCollection.isSelected,
        Tristate.isFalse,
      );
      handle.dispose();
      // De vuelta, y otra vez «Mes», llevan al mes en curso.
      await tap(tester, find.text('Mes'));
      expect(find.text('Diciembre'), findsOneWidget);
      expect(rows(tester), ['food L 100.00 100 %']);
    });

    testWidgets('the arrows go month by month and the bars follow', (
      tester,
    ) async {
      await open(tester, entries);
      final next = find.byTooltip('Mes siguiente');
      IconButton button(Finder tooltip) => tester.widget<IconButton>(
        find.ancestor(of: tooltip, matching: find.byType(IconButton)).first,
      );
      expect(button(next).onPressed, isNull, reason: 'no hay enero todavía');
      for (var month = 11; month >= 7; month--) {
        await tap(tester, find.byTooltip('Mes anterior'));
      }
      expect(find.text('Julio'), findsOneWidget);
      expect(bar(december), findsOneWidget);
      // Junio no está entre las barras: se corren y siguen teniendo meses a los
      // dos lados.
      await tap(tester, find.byTooltip('Mes anterior'));
      expect(find.text('Junio'), findsOneWidget);
      expect(bar(december), findsNothing);
      expect(bar(DateTime(2026, 7)), findsOneWidget);
      expect(bar(DateTime(2026, 2)), findsOneWidget);
      await tap(tester, find.byTooltip('Mes anterior'));
      expect(rows(tester), ['food L 5.00 100 %']);
      // Volver no pide otra vez las barras que ya se vieron.
      server.requests.clear();
      await tap(tester, find.byTooltip('Mes siguiente'));
      await tap(tester, find.byTooltip('Mes siguiente'));
      await tap(tester, find.byTooltip('Mes siguiente'));
      expect(find.text('Agosto'), findsOneWidget);
      expect(bar(december), findsOneWidget);
      expect(
        server.requests.where((r) => r['granularity'] == 'month'),
        isEmpty,
      );
    });

    testWidgets('weeks go from Monday to Sunday', (tester) async {
      await open(tester, [
        spent(dec(20), 700),
        spent(dec(21), 100),
        spent(dec(27), 200),
        spent(dec(28), 50),
      ]);
      await tap(tester, find.text('Semana'));
      expect(rows(tester), ['food L 0.50 100 %']);
      await tap(tester, bar(dec(21)));
      expect(find.text('21–27 dic'), findsOneWidget);
      expect(rows(tester), ['food L 3.00 100 %']);
      expect(server.requests.last['granularity'], 'day');
    });

    testWidgets('years add up their months', (tester) async {
      await open(tester, [
        spent(DateTime(2025, 3), 700),
        spent(DateTime(2025, 9), 300),
        spent(dec(1), 50),
      ]);
      final handle = tester.ensureSemantics();
      await tap(tester, find.text('Año'));
      expect(tester.getSemantics(bar(DateTime(2025))).label, '2025: L 10.00');
      expect(bar(DateTime(2023)), findsOneWidget);
      await tap(tester, bar(DateTime(2025)));
      expect(rows(tester), ['food L 10.00 100 %']);
      handle.dispose();
    });

    testWidgets('they count what came in when that is what is chosen', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, [earned(nov(2), 900), spent(dec(1), 50)]);
      await tap(tester, find.text('Entró'));
      expect(tester.getSemantics(bar(november)).label, 'noviembre: L 9.00');
      expect(find.text('Sin ingresos en este período.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('on the first day of the month they are still there', (
      tester,
    ) async {
      now = DateTime(2027, 1, 1, 8);
      await open(tester, entries);
      expect(find.textContaining('No hay ingresos o gastos'), findsOneWidget);
      expect(bar(DateTime(2027)), findsOneWidget);
      await tap(tester, bar(december));
      expect(find.text('Diciembre 2026'), findsOneWidget);
      expect(rows(tester), ['food L 100.00 100 %']);
    });

    testWidgets('without their amounts they still take you there', (
      tester,
    ) async {
      await open(
        tester,
        entries,
        before: (server) => server.failing = (f) => f['granularity'] == 'month',
      );
      expect(find.text('No pudimos cargar las barras.'), findsOneWidget);
      await tap(tester, bar(november));
      expect(rows(tester), ['home L 200.00 100 %']);
    });

    testWidgets('hidden totals hide every amount', (tester) async {
      final handle = tester.ensureSemantics();
      final privacy = PrivacyController()..setHideTotals(true);
      addTearDown(privacy.dispose);
      await open(tester, entries, privacy: privacy);
      expect(
        find.textContaining(RegExp(r'\d\.\d\d'), findRichText: true),
        findsNothing,
      );
      expect(tester.getSemantics(bar(november)).label, 'noviembre: oculto');
      expect(said('•••• menos que al 28 de noviembre'), findsOneWidget);
      handle.dispose();
    });
  });

  group('when something fails', () {
    final entries = [spent(nov(4), 20000), spent(dec(4), 10000)];

    testWidgets('a period that cannot be loaded leaves what was there', (
      tester,
    ) async {
      await open(tester, entries);
      server.failing = (f) => f['from'] == '2026-11-01';
      await tap(tester, bar(november));
      expect(find.text('No pudimos cargar «Noviembre».'), findsOneWidget);
      // El nombre y las cifras son los de diciembre.
      expect(find.text('Diciembre'), findsOneWidget);
      expect(rows(tester), ['food L 100.00 100 %']);
      server.failing = null;
      await tap(tester, find.text('Reintentar'));
      expect(find.text('Noviembre'), findsOneWidget);
      expect(rows(tester), ['food L 200.00 100 %']);
      expect(find.textContaining('No pudimos'), findsNothing);
    });

    testWidgets(
      'a refresh that fails in the middle of a change does not mix periods',
      (tester) async {
        await open(tester, entries);
        final gate = Completer<void>();
        server.waiting = (f) => f['from'] == '2026-01-01' ? gate.future : null;
        await tester.tap(find.text('Año'));
        await tester.pump();
        server
          ..waiting = null
          ..failing = (_) => true;
        refresh.fire();
        await tester.pumpAndSettle();
        gate.complete();
        await tester.pumpAndSettle();
        expect(find.text('Diciembre'), findsOneWidget);
        expect(rows(tester), ['food L 100.00 100 %']);
        expect(find.text('No pudimos cargar «2026».'), findsOneWidget);
      },
    );

    testWidgets('a slow answer never replaces a later choice', (tester) async {
      await open(tester, entries);
      final gate = Completer<void>();
      server.waiting = (f) => f['from'] == '2026-11-01' ? gate.future : null;
      await tester.tap(bar(november));
      await tester.pump();
      server.waiting = null;
      await tap(tester, bar(december));
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Diciembre'), findsOneWidget);
      expect(rows(tester), ['food L 100.00 100 %']);
    });

    testWidgets('an update in the background fails in silence', (tester) async {
      await open(tester, entries);
      server.failing = (_) => true;
      refresh.fire();
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsNothing);
      expect(rows(tester), ['food L 100.00 100 %']);
      expect(said('L 100.00 menos que al 28 de noviembre'), findsOneWidget);
    });

    testWidgets('an update brings the new figures without skeletons', (
      tester,
    ) async {
      await open(tester, entries);
      await tap(tester, bar(november));
      server.entries.add(spent(nov(5), 5000));
      refresh.fire();
      await tester.pump();
      expect(find.byType(Skeleton), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Noviembre'), findsOneWidget);
      expect(rows(tester), ['food L 250.00 100 %']);
    });
  });

  testWidgets('past midnight the name is still that of the figures', (
    tester,
  ) async {
    now = DateTime(2026, 12, 31, 23, 59);
    await open(tester, [spent(dec(4), 10000), spent(DateTime(2027), 700)]);
    now = DateTime(2027, 1, 1, 0, 1);
    await tap(tester, find.text('Entró'));
    await tap(tester, find.text('Salió'));
    expect(find.text('Diciembre'), findsOneWidget);
    expect(rows(tester), ['food L 100.00 100 %']);
    // Al actualizar, «este mes» ya es enero.
    refresh.fire();
    await tester.pumpAndSettle();
    expect(find.text('Enero'), findsOneWidget);
    expect(rows(tester), ['food L 7.00 100 %']);
  });

  group('by category', () {
    testWidgets('its share of the total and how much it changed', (
      tester,
    ) async {
      categories = const [
        Category(
          id: 'food',
          name: 'food',
          kind: 'expense',
          color: '#d9622b',
          icon: 'pizza',
          archived: false,
        ),
      ];
      await open(tester, [
        spent(nov(1), 5000),
        spent(nov(1), 4000, category: 'home'),
        spent(nov(1), 1000, category: 'same'),
        spent(dec(1), 6000),
        spent(dec(1), 2500, category: 'home'),
        spent(dec(1), 1000, category: 'same'),
        spent(dec(1), 500, category: 'new'),
      ]);
      expect(rows(tester), [
        'food L 60.00 60 %',
        'home L 25.00 25 %',
        'same L 10.00 10 %',
        'new L 5.00 5 %',
      ]);
      expect(
        [
          for (final name in ['food', 'home', 'same', 'new'])
            (row(tester, name).change, row(tester, name).strongChange),
        ],
        [
          // Lo que subió es de lo que conviene fijarse.
          ('L 10.00 más', true),
          ('L 15.00 menos', false),
          ('igual', false),
          ('nuevo', false),
        ],
      );
      // La barra es su parte del total y del color de su ficha.
      expect(row(tester, 'food').ratio, .6);
      expect(row(tester, 'food').color, categoryColor('#d9622b'));
      // Los importes terminan donde termina la barra.
      final edge = tester
          .getRect(find.byType(LinearProgressIndicator).first)
          .right;
      for (final amount in ['L 60.00', 'L 25.00', 'L 5.00', '15.00 menos']) {
        final finder = find.descendant(
          of: find.byType(RankedRow),
          matching: find.textContaining(amount),
        );
        expect(tester.getRect(finder).right, closeTo(edge, .6), reason: amount);
      }
    });

    testWidgets('the largest five; the rest in a line until «Ver todo»', (
      tester,
    ) async {
      await open(tester, [
        for (var i = 0; i < 7; i++)
          spent(dec(1), (7 - i) * 1000, category: 'c$i'),
      ]);
      expect(rows(tester), hasLength(5));
      expect(find.text('Otras 2 · L 30.00'), findsOneWidget);
      await tap(tester, find.text('Ver todo'));
      expect(rows(tester), hasLength(7));
      expect(find.textContaining('Otras'), findsNothing);
      await tap(tester, find.text('Ver menos'));
      expect(rows(tester), hasLength(5));
    });

    testWidgets('one without category is counted but has no detail to open', (
      tester,
    ) async {
      await open(tester, [
        spent(dec(1), 1000, category: 'none'),
        spent(dec(1), 3000),
      ]);
      expect(rows(tester), ['food L 30.00 75 %', 'none L 10.00 25 %']);
      await tap(tester, find.text('none'));
      expect(find.byType(CategoryNotesSheet), findsNothing);
      await tap(tester, find.text('food'));
      expect(find.byType(CategoryNotesSheet), findsOneWidget);
    });

    testWidgets('its detail is that of the month being looked at', (
      tester,
    ) async {
      await open(tester, [spent(nov(1), 1000), spent(dec(1), 3000)]);
      await tap(tester, bar(november));
      await tap(tester, find.text('food'));
      expect(server.noteRequests.single['from'], '2026-11-01');
      expect(server.noteRequests.single['to'], '2026-11-30');
    });
  });

  group('by account', () {
    setUp(() {
      accounts = [
        account('bank', 'Promerica', 'HNL', 0),
        account('cash', 'Efectivo', 'HNL', 0),
        account('old', 'Vieja', 'HNL', 0, archived: true),
        account('usd', 'Dólares', 'USD', 0),
      ];
    });
    final entries = [
      spent(dec(1), 5000),
      spent(dec(2), 3000, account: 'cash'),
      spent(dec(3), 2000, account: 'old'),
      earned(dec(3), 4000, account: 'cash'),
      spent(nov(3), 700, account: 'cash'),
      spent(nov(3), 300),
    ];
    List<Map<String, String>> byAccount() => [
      for (final r in server.requests)
        if (r.containsKey('accountId')) r,
    ];

    testWidgets('adds up to the total, archived accounts included', (
      tester,
    ) async {
      await open(tester, entries);
      expect(byAccount(), isEmpty, reason: 'no se piden hasta abrirlo');
      await tap(tester, find.text('Por cuenta'));
      expect(rows(tester), [
        'Promerica L 50.00 50 %',
        'Efectivo L 30.00 30 %',
        'Vieja (archivada) L 20.00 20 %',
      ]);
      expect(byAccount(), hasLength(3), reason: 'la de dólares no hace falta');
      // Pasar a lo que entró, o ir y volver, no pide nada más.
      await tap(tester, find.text('Entró'));
      expect(rows(tester), ['Efectivo L 40.00 100 %']);
      await tap(tester, find.text('Por categoría'));
      await tap(tester, find.text('Por cuenta'));
      expect(byAccount(), hasLength(3));
    });

    testWidgets('never shows another period under the new name', (
      tester,
    ) async {
      await open(tester, entries);
      await tap(tester, find.text('Por cuenta'));
      final gate = Completer<void>();
      server.waiting = (f) => f.containsKey('accountId') ? gate.future : null;
      await tester.tap(bar(november));
      // Lo que tarda la cifra en contar hasta la del nuevo periodo.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Noviembre'), findsOneWidget);
      expect(find.text('L 10.00'), findsWidgets);
      expect(rows(tester), isEmpty);
      expect(find.byType(Skeleton), findsWidgets);
      gate.complete();
      await tester.pumpAndSettle();
      expect(rows(tester), ['Efectivo L 7.00 70 %', 'Promerica L 3.00 30 %']);
    });

    testWidgets('leaving and coming back while it loads still gets there', (
      tester,
    ) async {
      await open(tester, entries);
      final gate = Completer<void>();
      server.waiting = (f) => f.containsKey('accountId') ? gate.future : null;
      await tester.tap(find.text('Por cuenta'));
      await tester.pump();
      await tester.tap(find.text('Por categoría'));
      await tester.pump();
      await tester.tap(find.text('Por cuenta'));
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(rows(tester), hasLength(3));
      expect(byAccount(), hasLength(3));
    });

    testWidgets('says when it fails and can be retried', (tester) async {
      await open(
        tester,
        entries,
        before: (server) => server.failing = (f) => f['accountId'] == 'cash',
      );
      await tap(tester, find.text('Por cuenta'));
      expect(find.text('No pudimos cargar las cuentas.'), findsOneWidget);
      server.failing = null;
      await tap(tester, find.text('Reintentar'));
      expect(rows(tester), hasLength(3));
    });

    testWidgets('what belongs to no known account is said too', (tester) async {
      await open(tester, [...entries, spent(dec(4), 10000, account: 'gone')]);
      await tap(tester, find.text('Por cuenta'));
      expect(rows(tester).last, 'Otras cuentas L 100.00 50 %');
    });

    testWidgets('an account opens its movements of that month', (tester) async {
      await open(tester, entries);
      await tap(tester, find.text('Por cuenta'));
      await tap(tester, find.text('Efectivo'));
      final preset = opened.single;
      expect(preset.kind, 'expense');
      expect(preset.accountId, 'cash');
      expect(preset.from, december);
      expect(preset.to, dec(28));
    });

    testWidgets('is not offered with one account to look at', (tester) async {
      await open(tester, entries, initialAccount: 'cash');
      expect(find.text('Solo Efectivo'), findsOneWidget);
      expect(find.text('Por cuenta'), findsNothing);
      expect(rows(tester), ['food L 30.00 100 %']);
    });
  });

  group('the currency', () {
    setUp(() {
      accounts = [
        account('bank', 'Promerica', 'HNL', 0),
        account('usd', 'Dólares', 'USD', 0),
      ];
    });
    final entries = [
      spent(nov(3), 900, account: 'usd', currency: 'USD'),
      spent(dec(3), 5000),
    ];

    testWidgets('comes back by itself after a month without lempiras', (
      tester,
    ) async {
      await open(tester, entries);
      expect(find.text('Diciembre · HNL'), findsOneWidget);
      await tap(tester, bar(november));
      expect(find.text('Noviembre · USD'), findsOneWidget);
      expect(rows(tester), [r'food $9.00 100 %']);
      await tap(tester, bar(december));
      expect(find.text('Diciembre · HNL'), findsOneWidget);
      expect(rows(tester), ['food L 50.00 100 %']);
    });

    testWidgets('chosen by hand, it stays; another account lets it go', (
      tester,
    ) async {
      await open(tester, entries);
      await tap(tester, find.byTooltip('Filtros'));
      server.requests.clear();
      await tap(tester, find.widgetWithText(ChoiceChip, 'USD'));
      expect(server.requests, isEmpty, reason: 'no hace falta pedir nada');
      expect(find.text('Diciembre · USD'), findsOneWidget);
      expect(find.textContaining('No hay ingresos o gastos'), findsOneWidget);
      await tap(tester, bar(november));
      expect(rows(tester), [r'food $9.00 100 %']);
      await tap(tester, bar(december));
      await tap(tester, find.byTooltip('Filtros'));
      await tap(tester, find.widgetWithText(ChoiceChip, 'Promerica'));
      expect(find.text('Diciembre'), findsOneWidget);
      expect(rows(tester), ['food L 50.00 100 %']);
    });
  });

  group('the filters', () {
    testWidgets('other dates have no bars and light no tab', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, [spent(nov(29), 700), spent(dec(3), 300)]);
      await tap(tester, find.byTooltip('Filtros'));
      expect(find.text('Moneda'), findsNothing);
      expect(find.text('Cuenta'), findsNothing);
      await tap(tester, find.text('Últimos 30 días'));
      expect(find.text('30 días'), findsOneWidget);
      expect(find.byType(PeriodBars), findsNothing);
      expect(find.text('L 10.00'), findsWidgets);
      for (final tab in ['Semana', 'Mes', 'Año']) {
        expect(
          tester.getSemantics(find.text(tab)).flagsCollection.isSelected,
          Tristate.isFalse,
          reason: tab,
        );
      }
      await tap(tester, find.text('Mes'));
      expect(find.byType(PeriodBars), findsOneWidget);
      expect(find.text('L 3.00'), findsWidgets);
      handle.dispose();
    });

    testWidgets('a range of one’s own', (tester) async {
      await open(tester, [spent(dec(3), 300)]);
      await tap(tester, find.byTooltip('Filtros'));
      await tap(tester, find.text('Otro rango…'));
      await tap(tester, find.text('Save'));
      expect(find.text('1 dic – 28 dic'), findsOneWidget);
      expect(find.byType(PeriodBars), findsNothing);
      expect(rows(tester), ['food L 3.00 100 %']);
    });
  });

  testWidgets('opening costs four requests and moving at most three', (
    tester,
  ) async {
    accounts = [
      for (var i = 0; i < 7; i++) account('a$i', 'Cuenta $i', 'HNL', 0),
    ];
    await open(tester, [spent(nov(3), 700), spent(dec(3), 300)]);
    expect(server.requests, hasLength(4));
    final all = [...server.requests];
    server.requests.clear();
    // Un mes ya terminado se compara con el anterior entero: uno menos.
    await tap(tester, bar(november));
    expect(server.requests, hasLength(2));
    all.addAll(server.requests);
    server.requests.clear();
    await tap(tester, find.text('Año'));
    expect(server.requests, hasLength(4), reason: 'con sus propias barras');
    all.addAll(server.requests);
    await tap(tester, find.text('Por cuenta'));
    all.addAll(server.requests);
    expect(finance.catalogs, 1, reason: 'cuentas y categorías no se repiten');
    // Nada de esto borra la copia del mes con que abre Billetera.
    for (final request in all) {
      final path = Uri(
        path: '/workspaces/w/statistics',
        queryParameters: request,
      ).toString();
      expect(ResponseSnapshot.keeps(path), isFalse, reason: path);
    }
  });
}
