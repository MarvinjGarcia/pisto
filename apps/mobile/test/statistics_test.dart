import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/features/movements/movements_preset.dart';
import 'package:money_manager/features/statistics/category_breakdown.dart';
import 'package:money_manager/features/statistics/category_notes_sheet.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movements_test.dart' as fixtures show accounts;
import 'widget_test.dart' show FakeAuth, FakeFinance;

import 'package:money_manager/core/widgets/pisto_loader.dart';

const hugeIncome = '900719925474099101';

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Respuesta de la API para los filtros recibidos. Los importes incluyen uno
/// por encima de 2^53 para comprobar que nada pasa por `double`.
Map<String, dynamic> reportJson(
  Map<String, String> filters, {
  bool empty = false,
  bool two = false,
  bool previous = true,
}) {
  final from = DateTime.parse(filters['from']!);
  final to = DateTime.parse(filters['to']!);
  final length = to.difference(from).inDays + 1;
  final previousTo = from.subtract(const Duration(days: 1));
  final previousFrom = previousTo.subtract(Duration(days: length - 1));
  List<Map<String, dynamic>> totals(bool current) => empty && current
      ? []
      : [
          {
            'currency': 'HNL',
            'income': current ? hugeIncome : '0',
            'expense': current ? '1250' : '1000',
            'net': current ? '900719925474097851' : '-1000',
            'count': current ? 2 : 1,
          },
          if (two)
            {
              'currency': 'USD',
              'income': current ? '50000' : '0',
              'expense': current ? '2500' : '1000',
              'net': current ? '47500' : '-1000',
              'count': current ? 3 : 1,
            },
        ];
  List<Map<String, dynamic>> categories(bool current) => empty && current
      ? []
      : [
          {
            'currency': 'HNL',
            'kind': 'expense',
            'id': 'food',
            'name': 'Comida',
            'amount': current ? '1250' : '1000',
            'count': 1,
          },
          if (current)
            {
              'currency': 'HNL',
              'kind': 'income',
              'id': 'salary',
              'name': 'Salario',
              'amount': hugeIncome,
              'count': 1,
            },
          if (two && current)
            {
              'currency': 'USD',
              'kind': 'expense',
              'id': 'food',
              'name': 'Comida',
              'amount': '2500',
              'count': 3,
            },
        ];
  final series = empty
      ? <Map<String, dynamic>>[]
      : [
          for (final (i, income, expense) in [
            (0, hugeIncome, '0'),
            (1, '0', '1250'),
            (2, '0', '0'),
          ])
            {
              'period': _day(from.add(Duration(days: i))),
              'currency': 'HNL',
              'income': income,
              'expense': expense,
              'net': i == 0
                  ? hugeIncome
                  : i == 1
                  ? '-1250'
                  : '0',
            },
        ];
  return {
    'timezone': 'America/Tegucigalpa',
    'from': filters['from'],
    'to': filters['to'],
    'granularity': filters['granularity'] ?? 'month',
    'totals': totals(true),
    'monthly': series,
    'series': series,
    'categories': categories(true),
    if (filters['compare'] == 'previous' && previous)
      'previous': {
        'from': _day(previousFrom),
        'to': _day(previousTo),
        'totals': totals(false),
        'categories': categories(false),
      },
  };
}

/// Respuesta del reparto por nota de una categoría sin ninguna nota con nombre.
Map<String, dynamic> emptyNotes() => {
  'items': <Map<String, dynamic>>[],
  'unnamed': {'amount': '0', 'count': 0},
  'rest': {'amount': '0', 'count': 0},
  'total': {'amount': '0', 'count': 0},
};

class FakeStatistics implements StatisticsRepository {
  final requests = <Map<String, String>>[];
  final balanceRequests = <Map<String, String>>[];

  /// Peticiones del reparto por nota y lo que responde (por omisión, una
  /// categoría sin ninguna nota con nombre); `failNotes` simula un error.
  final noteRequests = <Map<String, String>>[];
  Map<String, dynamic> notesResponse = emptyNotes();
  bool failNotes = false;
  Completer<CategoryNotes>? notesGate;
  @override
  Future<CategoryNotes> categoryNotes(
    String workspace,
    Map<String, String> filters,
  ) async {
    noteRequests.add(Map.of(filters));
    final gate = notesGate;
    if (gate != null) return gate.future;
    if (failNotes) throw Exception('private error');
    return CategoryNotes(notesResponse);
  }

  /// Respuestas manuales, en el orden en que se pidan.
  final queue = <Completer<Statistics>>[];
  bool fail = false, empty = false, two = false, failBalance = false;
  bool previous = true;
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    if (queue.isNotEmpty) return queue.removeAt(0).future;
    if (fail) throw Exception('private error');
    return Statistics(
      reportJson(filters, empty: empty, two: two, previous: previous),
    );
  }

  @override
  Future<BalanceSeries> balanceSeries(
    String workspace,
    Map<String, String> filters,
  ) async {
    balanceRequests.add(Map.of(filters));
    if (failBalance) throw Exception('private error');
    final from = DateTime.parse(filters['from']!);
    List<Map<String, dynamic>> points(int start, int step) => [
      for (var i = 0; i < 30; i++)
        {
          'period': _day(from.add(Duration(days: i))),
          'end': _day(from.add(Duration(days: i))),
          'balance': '${start + i * step}',
        },
    ];
    return BalanceSeries({
      'series': [
        {'currency': 'HNL', 'start': '100000', 'points': points(100000, 5000)},
        if (two)
          {'currency': 'USD', 'start': '20000', 'points': points(20000, 0)},
      ],
    });
  }
}

class MultiFinance extends FakeFinance {
  @override
  Future<List<Account>> accounts(String id) async => fixtures.accounts;
}

const space = Workspace(
  id: 'one',
  name: 'Personal',
  currency: 'HNL',
  role: 'viewer',
);
final today = DateTime(2026, 10, 10, 15);

void main() {
  test('ratios retain BigInt precision and handle zeros and bounds', () {
    expect(chartRatio(hugeIncome, BigInt.parse('1801439850948198202')), .5);
    expect(chartRatio('0', BigInt.zero), 0);
    expect(chartRatio('-10', BigInt.one), 0);
    expect(chartRatio('10', BigInt.one), 1);
  });

  group('repository', () {
    Future<void> withApi(
      Future<void> Function(ApiClient api) body,
      http.Response Function(http.Request request) respond,
    ) async {
      final auth = FakeAuth('user');
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: auth,
        transport: MockClient((request) async => respond(request)),
      );
      await body(api);
      api.dispose();
      await auth.events.close();
    }

    test(
      'statistics sends the range, granularity, comparison and filters',
      () async {
        await withApi(
          (api) async {
            final result = await ApiStatisticsRepository(api)
                .statistics('one', {
                  'from': '2026-09-11',
                  'to': '2026-10-10',
                  'granularity': 'day',
                  'compare': 'previous',
                  'accountId': 'cash',
                });
            expect(result.granularity, 'day');
            expect(result.totals.single.income, BigInt.parse(hugeIncome));
            expect(result.series, hasLength(3));
            expect(result.series.first.period, DateTime(2026, 9, 11));
            expect(
              result.previous!.totalsFor('HNL')!.expense,
              BigInt.from(1000),
            );
            expect(
              result.categoriesFor('HNL', 'expense').single.name,
              'Comida',
            );
          },
          (request) {
            expect(request.method, 'GET');
            expect(request.url.path, '/api/v1/workspaces/one/statistics');
            expect(request.url.queryParameters, {
              'from': '2026-09-11',
              'to': '2026-10-10',
              'granularity': 'day',
              'compare': 'previous',
              'accountId': 'cash',
            });
            expect(request.headers['Authorization'], 'Bearer synthetic-token');
            return http.Response(
              jsonEncode(
                reportJson({
                  'from': '2026-09-11',
                  'to': '2026-10-10',
                  'granularity': 'day',
                  'compare': 'previous',
                }),
              ),
              200,
            );
          },
        );
      },
    );

    test('an older API without series or previous still parses', () async {
      await withApi(
        (api) async {
          final result = await ApiStatisticsRepository(api)
              .statistics('one', {'from': '2026-01-01', 'to': '2026-10-09'});
          expect(result.granularity, 'month');
          expect(result.previous, isNull);
          expect(result.series.single.period, DateTime(2026, 10));
          expect(result.series.single.expense, BigInt.from(1250));
        },
        (_) => http.Response(
          jsonEncode({
            'timezone': 'America/Tegucigalpa',
            'from': '2026-01-01',
            'to': '2026-10-09',
            'totals': [],
            'monthly': [
              {
                'month': '2026-10',
                'currency': 'HNL',
                'income': '0',
                'expense': '1250',
                'net': '-1250',
              },
            ],
            'categories': [],
          }),
          200,
        ),
      );
    });

    test('balance-series sends its filters and keeps balances exact', () async {
      await withApi(
        (api) async {
          final result = await ApiStatisticsRepository(api).balanceSeries(
            'one',
            {'from': '2026-09-11', 'to': '2026-10-10', 'granularity': 'day'},
          );
          final hnl = result.of('HNL')!;
          expect(hnl.start, BigInt.from(9007199254740993));
          expect(hnl.points.single.balance, BigInt.parse('-9007199254740995'));
          expect(hnl.last, BigInt.parse('-9007199254740995'));
          expect(result.of('USD'), isNull);
        },
        (request) {
          expect(request.url.path, '/api/v1/workspaces/one/balance-series');
          expect(request.url.queryParameters['granularity'], 'day');
          return http.Response(
            jsonEncode({
              'series': [
                {
                  'currency': 'HNL',
                  'start': '9007199254740993',
                  'points': [
                    {
                      'period': '2026-10-10',
                      'end': '2026-10-10',
                      'balance': '-9007199254740995',
                    },
                  ],
                },
              ],
            }),
            200,
          );
        },
      );
    });
  });

  group('screen', () {
    late FakeStatistics repository;
    final opened = <MovementsPreset>[];

    Future<void> render(
      WidgetTester tester, {
      String key = 'one',
      FakeStatistics? override,
      FinanceRepository? finance,
      bool settle = true,
      Listenable? refresh,
      String? initialAccount,
    }) async {
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatisticsScreen(
              key: ValueKey(key),
              workspace: space,
              finance: finance ?? FakeFinance(),
              repository: override ?? repository,
              onOpenMovements: opened.add,
              clock: () => today,
              refresh: refresh,
              initialAccount: initialAccount,
            ),
          ),
        ),
      );
      settle ? await tester.pumpAndSettle() : await tester.pump();
    }

    setUp(() {
      repository = FakeStatistics();
      opened.clear();
    });

    /// El botón de la hoja de detalle que lleva a los movimientos.
    final detailButton = find.descendant(
      of: find.byType(CategoryNotesSheet),
      matching: find.byType(FilledButton),
    );

    /// Las peticiones del periodo (llevan la comparación) y las de «Gastos por
    /// mes» (no la llevan).
    List<Map<String, String>> periodRequests(FakeStatistics repository) =>
        repository.requests.where((r) => r.containsKey('compare')).toList();
    List<Map<String, String>> monthRequests(FakeStatistics repository) =>
        repository.requests.where((r) => !r.containsKey('compare')).toList();

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Período y filtros'));
      await tester.pumpAndSettle();
    }

    /// Elige una opción del menú abierto.
    Future<void> choose(WidgetTester tester, String label) async {
      await tester.tap(
        find.ancestor(
          of: find.text(label).last,
          matching: find.byType(CheckedPopupMenuItem<String>),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// La primera fila de «En qué se fue».
    final firstCategory = find
        .descendant(
          of: find.byType(CategoryBreakdown),
          matching: find.byType(InkWell),
        )
        .first;

    testWidgets(
      'starts with this month, daily, compared with the previous period',
      (tester) async {
        await render(tester);
        expect(periodRequests(repository).single, {
          'from': '2026-10-01',
          'to': '2026-10-10',
          'granularity': 'day',
          'compare': 'previous',
        });
        // Después, los seis meses que terminan en este.
        expect(monthRequests(repository).single, {
          'from': '2026-05-01',
          'to': '2026-10-10',
          'granularity': 'month',
        });
        expect(find.text('Octubre'), findsOneWidget);
      },
    );

    testWidgets('shows exact amounts, even beyond 2^53, with currency symbol', (
      tester,
    ) async {
      await render(tester);
      expect(find.text('L 9,007,199,254,740,991.01'), findsOneWidget);
      expect(find.text('L 12.50'), findsWidgets);
    });

    testWidgets('compares expenses with the previous period', (tester) async {
      await render(tester);
      // La frase completa (el cambio y el tramo con el que se compara) vive en la
      // ayuda de la cifra.
      final comparison = find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            RegExp(r'↑ 25\.0 % más · vs\. 21 sep\w* – 30 sep\w*')
                .hasMatch(widget.message ?? ''),
      );
      expect(comparison, findsOneWidget);
      expect(find.textContaining('más · vs.'), findsNothing);
    });

    testWidgets(
      'a category shows name, amount and bar; its share is read aloud',
      (tester) async {
        final handle = tester.ensureSemantics();
        await render(tester);
        expect(find.text('En qué se fue'), findsOneWidget);
        expect(find.text('Comida'), findsOneWidget);
        // El porcentaje y la variación ya no ocupan una línea a la vista…
        expect(find.textContaining('100.0 %'), findsNothing);
        expect(find.textContaining(RegExp(r'\d+ movimientos?')), findsNothing);
        // …pero se leen con la fila.
        expect(
          tester.getSemantics(find.text('Comida')).value,
          '100.0 % · ↑ 25.0 % frente al período anterior',
        );
        handle.dispose();
      },
    );

    testWidgets('each month can be chosen and read with its exact amount', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await render(tester);
      expect(find.text('Gastos por mes'), findsOneWidget);
      expect(find.text('últimos 6'), findsOneWidget);
      for (final month in ['may', 'jun', 'jul', 'ago', 'oct']) {
        expect(find.text(month), findsOneWidget, reason: month);
      }
      // Lo gastado en mayo (L 12.50), exacto para el lector de pantalla.
      final may = find.bySemanticsLabel(RegExp(r'^mayo( 2026)?: L 12\.50$'));
      expect(may, findsOneWidget);
      // Al abrir, la cifra corta va sobre el mes actual (sin gastos); al tocar
      // mayo, sobre mayo.
      expect(find.text('0').hitTestable(), findsOneWidget);
      await tester.tap(find.text('may'));
      await tester.pumpAndSettle();
      expect(find.text('12').hitTestable(), findsOneWidget);
      expect(find.text('0').hitTestable(), findsNothing);
      expect(
        tester.getSemantics(may).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      handle.dispose();
    });

    testWidgets(
      'when the months cannot be loaded the rest stays and it can retry',
      (tester) async {
        final failing = _FailingMonths();
        await render(tester, override: failing);
        expect(find.text('No pudimos cargar los meses.'), findsOneWidget);
        expect(find.text('L 9,007,199,254,740,991.01'), findsOneWidget);
        failing.failMonths = false;
        await tester.tap(find.widgetWithText(TextButton, 'Reintentar'));
        await tester.pumpAndSettle();
        expect(find.text('No pudimos cargar los meses.'), findsNothing);
        expect(find.text('oct'), findsOneWidget);
      },
    );

    testWidgets(
      'without a comparison basis it says so instead of a percentage',
      (tester) async {
        repository.previous = false;
        await render(tester);
        expect(
          find.textContaining('más que el período anterior'),
          findsNothing,
        );
        expect(find.textContaining('· vs.'), findsNothing);
      },
    );

    testWidgets('each period asks for its own range and granularity', (
      tester,
    ) async {
      await render(tester);
      // Las pestañas y, en el menú del nombre del periodo, los demás.
      final tabs = {
        'Semana': ('2026-10-04', '2026-10-10', 'day', '4 oct – 10 oct'),
        'Año': ('2026-01-01', '2026-10-10', 'month', '2026'),
        'Mes': ('2026-10-01', '2026-10-10', 'day', 'Octubre'),
      };
      for (final MapEntry(key: tab, value: expected) in tabs.entries) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        final request = periodRequests(repository).last;
        expect(
          (request['from'], request['to'], request['granularity']),
          (expected.$1, expected.$2, expected.$3),
          reason: tab,
        );
        expect(find.text(expected.$4), findsOneWidget, reason: tab);
      }
      // Los meses terminan hoy en las tres: no se vuelven a pedir.
      expect(monthRequests(repository), hasLength(1));
      final menu = {
        '30 días': ('2026-09-11', '2026-10-10', 'day'),
        '90 días': ('2026-07-13', '2026-10-10', 'week'),
        'Mes anterior': ('2026-09-01', '2026-09-30', 'day'),
      };
      for (final MapEntry(key: label, value: expected) in menu.entries) {
        await openMenu(tester);
        await choose(tester, label);
        final request = periodRequests(repository).last;
        expect(
          (request['from'], request['to'], request['granularity']),
          expected,
          reason: label,
        );
        expect(request['compare'], 'previous');
      }
      // El mes anterior termina en septiembre: sus seis meses son otros.
      expect(find.text('Septiembre'), findsOneWidget);
      expect(monthRequests(repository).last, {
        'from': '2026-04-01',
        'to': '2026-09-30',
        'granularity': 'month',
      });
    });

    testWidgets('filtering by account sends it and the chip removes it', (
      tester,
    ) async {
      await render(tester, finance: MultiFinance());
      await openMenu(tester);
      await choose(tester, 'bank · HNL');
      expect(periodRequests(repository).last['accountId'], 'bank');
      expect(monthRequests(repository).last['accountId'], 'bank');
      // La cuenta elegida se ve bajo las pestañas.
      expect(find.text('Solo bank'), findsOneWidget);
      await tester.tap(find.byTooltip('Ver todas las cuentas'));
      await tester.pumpAndSettle();
      expect(periodRequests(repository).last.containsKey('accountId'), isFalse);
      expect(find.text('Solo bank'), findsNothing);
      // También desde el menú.
      await openMenu(tester);
      await choose(tester, 'cash · HNL');
      await openMenu(tester);
      await choose(tester, 'Todas las cuentas');
      expect(periodRequests(repository).last.containsKey('accountId'), isFalse);
    });

    testWidgets('opening from an account starts filtered by it', (
      tester,
    ) async {
      await render(tester, finance: MultiFinance(), initialAccount: 'bank');
      expect(periodRequests(repository).first['accountId'], 'bank');
      expect(find.text('Solo bank'), findsOneWidget);
    });

    testWidgets(
      'currencies are shown one at a time and switching does not refetch',
      (tester) async {
        repository.two = true;
        await render(tester);
        expect(find.text('Octubre · HNL'), findsOneWidget);
        expect(find.text('L 9,007,199,254,740,991.01'), findsOneWidget);
        expect(find.text(r'$25.00'), findsNothing);
        final requests = repository.requests.length;
        await openMenu(tester);
        await choose(tester, 'USD');
        expect(find.text(r'$25.00'), findsWidgets);
        expect(find.text('L 9,007,199,254,740,991.01'), findsNothing);
        expect(find.text('Octubre · USD'), findsOneWidget);
        expect(repository.requests.length, requests);
      },
    );

    testWidgets(
      'a category opens its detail, which leads to Movimientos with the filters',
      (tester) async {
        await render(tester);
        await tester.tap(find.text('Comida'));
        await tester.pumpAndSettle();
        // Tocar la categoría abre su detalle; todavía no se sale de Estadísticas.
        expect(find.byType(CategoryNotesSheet), findsOneWidget);
        expect(opened, isEmpty);
        expect(repository.noteRequests.single, {
          'from': '2026-10-01',
          'to': '2026-10-10',
          'kind': 'expense',
          'categoryId': 'food',
          'currency': 'HNL',
        });
        await tester.tap(detailButton);
        await tester.pumpAndSettle();
        expect(find.byType(CategoryNotesSheet), findsNothing);
        final preset = opened.single;
        expect(preset.kind, 'expense');
        expect(preset.categoryId, 'food');
        expect(preset.accountId, isNull);
        expect(preset.from, DateTime(2026, 10));
        expect(preset.to, DateTime(2026, 10, 10));
      },
    );

    group('category detail', () {
      final inSheet = find.byType(CategoryNotesSheet);
      Future<void> openFirst(WidgetTester tester) async {
        await tester.tap(firstCategory);
        await tester.pumpAndSettle();
      }

      testWidgets('splits the category by note, with what is left over', (
        tester,
      ) async {
        repository.notesResponse = {
          'items': [
            {'note': 'Netflix', 'amount': '29800', 'count': 2},
            {'note': 'Spotify', 'amount': '9900', 'count': 1},
          ],
          'unnamed': {'amount': '1200', 'count': 2},
          'rest': {'amount': '8000', 'count': 1},
          'total': {'amount': '48900', 'count': 6},
        };
        await render(tester);
        await openFirst(tester);
        Finder text(String value) =>
            find.descendant(of: inSheet, matching: find.text(value));
        // Cabecera: la categoría, lo gastado, el rango y los movimientos.
        expect(text('Comida'), findsOneWidget);
        expect(
          find.descendant(
            of: inSheet,
            matching: find.textContaining('L 12.50 · '),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: inSheet,
            matching: find.textContaining(' · 1 movimiento'),
          ),
          findsOneWidget,
        );
        // Cada nota con su importe exacto, su parte y cuántas veces salió; lo
        // que junta varias, al final.
        expect(text('Netflix'), findsOneWidget);
        expect(text('L 298.00'), findsOneWidget);
        expect(text('60.9 % · 2 veces'), findsOneWidget);
        expect(text('Spotify'), findsOneWidget);
        expect(text('L 99.00'), findsOneWidget);
        expect(text('20.2 % · 1 vez'), findsOneWidget);
        expect(text('Otros'), findsOneWidget);
        expect(text('16.4 % · 1 vez'), findsOneWidget);
        expect(text('Sin detalle'), findsOneWidget);
        expect(text('2.5 % · 2 veces'), findsOneWidget);
        final order = [
          for (final label in ['Netflix', 'Spotify', 'Otros', 'Sin detalle'])
            tester.getTopLeft(text(label)).dy,
        ];
        expect(order, [...order]..sort());
      });

      testWidgets('without named notes it says how to get a detail', (
        tester,
      ) async {
        await render(tester);
        await openFirst(tester);
        expect(find.textContaining('Todavía no hay detalles'), findsOneWidget);
        expect(find.text('Otros'), findsNothing);
        // El camino a los movimientos sigue ahí.
        expect(detailButton, findsOneWidget);
      });

      testWidgets('a failure is generic and can be retried', (tester) async {
        repository.failNotes = true;
        await render(tester);
        await openFirst(tester);
        expect(find.text('No pudimos cargar el detalle.'), findsOneWidget);
        expect(find.textContaining('private error'), findsNothing);
        // También con error se puede ir a los movimientos.
        expect(
          find.widgetWithText(FilledButton, 'Ver el movimiento'),
          findsOneWidget,
        );
        repository.failNotes = false;
        repository.notesResponse = {
          'items': [
            {'note': 'Pupusas', 'amount': '1250', 'count': 1},
          ],
          'unnamed': {'amount': '0', 'count': 0},
          'rest': {'amount': '0', 'count': 0},
          'total': {'amount': '1250', 'count': 1},
        };
        await tester.tap(
          find.descendant(
            of: inSheet,
            matching: find.widgetWithText(FilledButton, 'Reintentar'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Pupusas'), findsOneWidget);
        expect(find.text('No pudimos cargar el detalle.'), findsNothing);
        expect(repository.noteRequests, hasLength(2));
      });

      testWidgets('shows progress while it loads', (tester) async {
        final gate = repository.notesGate = Completer<CategoryNotes>();
        await render(tester);
        await tester.tap(firstCategory);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.descendant(of: inSheet, matching: find.byType(PistoLoader)),
          findsOneWidget,
        );
        gate.complete(CategoryNotes(emptyNotes()));
        await tester.pumpAndSettle();
        expect(find.byType(PistoLoader), findsNothing);
      });

      testWidgets('follows the account being viewed', (tester) async {
        await render(tester, finance: MultiFinance());
        await openMenu(tester);
        await choose(tester, 'bank · HNL');
        await openFirst(tester);
        expect(repository.noteRequests.single['accountId'], 'bank');
        await tester.tap(detailButton);
        await tester.pumpAndSettle();
        expect(opened.single.accountId, 'bank');
      });

      testWidgets('income categories ask for income', (tester) async {
        await render(tester);
        await tester.tap(find.text('Entró'));
        await tester.pumpAndSettle();
        await openFirst(tester);
        expect(repository.noteRequests.single['kind'], 'income');
        expect(repository.noteRequests.single['categoryId'], 'salary');
      });

      testWidgets('is not offered when the module cannot open movements', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(900, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatisticsScreen(
                workspace: space,
                finance: FakeFinance(),
                repository: repository,
                clock: () => today,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await openFirst(tester);
        // Sin Movimientos adonde ir, el detalle se muestra sin el botón.
        expect(inSheet, findsOneWidget);
        expect(detailButton, findsNothing);
      });
    });

    testWidgets('income can be broken down too', (tester) async {
      await render(tester);
      expect(find.text('Salario'), findsNothing);
      // El reparto sigue a lo elegido en el resumen.
      await tester.tap(find.text('Entró'));
      await tester.pumpAndSettle();
      expect(find.text('De dónde vino'), findsOneWidget);
      expect(find.text('Ingresos por mes'), findsOneWidget);
      expect(find.text('Salario'), findsWidgets);
      expect(find.text('Comida'), findsNothing);
    });

    testWidgets('an empty period says so and keeps the filters', (
      tester,
    ) async {
      repository.empty = true;
      await render(tester);
      expect(
        find.text('No hay ingresos o gastos en este período.'),
        findsOneWidget,
      );
      expect(find.text('Semana'), findsOneWidget);
      expect(find.text('Octubre'), findsOneWidget);
    });

    testWidgets('nothing overflows with the font at 200 %', (tester) async {
      repository.two = true;
      tester.view.physicalSize = const Size(390, 4200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: StatisticsScreen(
              workspace: space,
              finance: MultiFinance(),
              repository: repository,
              clock: () => today,
              initialAccount: 'bank',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Con ingresos, el importe enorme de cada fila tampoco desborda.
      await tester.tap(find.text('Entró'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Salario'), findsOneWidget);
    });

    testWidgets('errors are generic and can be retried', (tester) async {
      repository.fail = true;
      await render(tester);
      expect(find.text('No pudimos cargar las estadísticas.'), findsOneWidget);
      expect(find.text('private error'), findsNothing);
      repository.fail = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Salió'), findsOneWidget);
    });

    testWidgets(
      'a slow answer to an earlier period cannot overwrite the latest one',
      (tester) async {
        final first = Completer<Statistics>();
        final second = Completer<Statistics>();
        repository.queue.addAll([first, second]);
        await render(tester, settle: false);
        // Mientras la primera sigue pendiente se elige otro periodo.
        await tester.tap(find.text('Semana'));
        await tester.pump();
        second.complete(
          Statistics(
            reportJson({
              'from': '2026-10-04',
              'to': '2026-10-10',
              'granularity': 'day',
              'compare': 'previous',
            }),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Salió'), findsOneWidget);
        first.complete(
          Statistics(
            reportJson({
              'from': '2026-10-01',
              'to': '2026-10-10',
              'granularity': 'day',
            }, empty: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Salió'), findsOneWidget);
        expect(find.text('4 oct – 10 oct'), findsOneWidget);
        expect(find.textContaining('No hay ingresos'), findsNothing);
      },
    );

    testWidgets('late response from a disposed workspace is ignored', (
      tester,
    ) async {
      final previous = FakeStatistics();
      final pending = Completer<Statistics>();
      previous.queue.add(pending);
      await render(tester, key: 'previous', override: previous, settle: false);
      await render(
        tester,
        key: 'next',
        override: FakeStatistics()..empty = true,
      );
      pending.complete(
        Statistics(
          reportJson({
            'from': '2026-10-01',
            'to': '2026-10-10',
            'granularity': 'day',
          }),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No hay ingresos o gastos en este período.'),
        findsOneWidget,
      );
      expect(find.text('Salió'), findsNothing);
      expect(previous.requests, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the shape of the report while it loads', (tester) async {
      final handle = tester.ensureSemantics();
      final pending = Completer<Statistics>();
      repository.queue.add(pending);
      await render(tester, settle: false);
      expect(find.byType(Skeleton), findsWidgets);
      expect(find.byType(PistoLoader), findsNothing);
      expect(find.bySemanticsLabel('Cargando estadísticas…'), findsOneWidget);
      pending.complete(
        Statistics(
          reportJson({
            'from': '2026-10-01',
            'to': '2026-10-10',
            'granularity': 'day',
          }),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
      expect(find.text('Salió'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a refresh signal keeps the period and the report in view', (
      tester,
    ) async {
      final refresh = _Signal();
      await render(tester, refresh: refresh);
      await tester.tap(find.text('Semana'));
      await tester.pumpAndSettle();
      final before = repository.requests.length;
      final pending = Completer<Statistics>();
      repository.queue.add(pending);
      refresh.fire();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(repository.requests.length, before + 1);
      expect(repository.requests.last['from'], '2026-10-04');
      expect(find.text('4 oct – 10 oct'), findsOneWidget);
      expect(find.text('Salió'), findsOneWidget);
      expect(find.byType(Skeleton), findsNothing);
      pending.complete(
        Statistics(
          reportJson({
            'from': '2026-10-04',
            'to': '2026-10-10',
            'granularity': 'day',
          }),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Salió'), findsOneWidget);
      // Los meses también se actualizan, sin dejar de verse.
      expect(monthRequests(repository), hasLength(2));
      expect(find.byType(Skeleton), findsNothing);
    });

    testWidgets('a failed refresh does not replace the report with an error', (
      tester,
    ) async {
      final refresh = _Signal();
      await render(tester, refresh: refresh);
      repository.fail = true;
      refresh.fire();
      await tester.pumpAndSettle();
      expect(find.text('Salió'), findsOneWidget);
      expect(find.text('No pudimos cargar las estadísticas.'), findsNothing);
    });
  });
}

/// «Gastos por mes» falla mientras [failMonths]; el informe del periodo, no.
class _FailingMonths extends FakeStatistics {
  bool failMonths = true;
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    if (failMonths && !filters.containsKey('compare')) {
      requests.add(Map.of(filters));
      throw Exception('private error');
    }
    return super.statistics(workspace, filters);
  }
}

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}
