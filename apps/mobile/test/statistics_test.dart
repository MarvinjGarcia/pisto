import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

Statistics report({bool empty = false, String currency = 'HNL'}) => Statistics({
  'timezone': 'America/Tegucigalpa',
  'from': '2026-05-01',
  'to': '2026-10-09',
  'totals': empty
      ? []
      : [
          {
            'currency': currency,
            'income': '900719925474099101',
            'expense': '1250',
            'net': '900719925474097851',
            'count': 2,
          },
        ],
  'monthly': empty
      ? []
      : [
          {
            'month': '2026-10',
            'currency': currency,
            'income': '900719925474099101',
            'expense': '1250',
            'net': '900719925474097851',
          },
        ],
  'categories': empty
      ? []
      : [
          {
            'currency': currency,
            'kind': 'expense',
            'id': null,
            'name': 'Comida',
            'amount': '1250',
            'count': 1,
          },
        ],
});

class FakeStatistics implements StatisticsRepository {
  final requests = <Map<String, String>>[];
  Completer<Statistics>? pending;
  bool fail = false, empty = false;
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    if (pending != null) return pending!.future;
    if (fail) throw Exception('private error');
    return report(empty: empty);
  }
}

const space = Workspace(
  id: 'one',
  name: 'Personal',
  currency: 'HNL',
  role: 'viewer',
);
void main() {
  test('ratios retain BigInt precision and handle zeros and bounds', () {
    expect(
      chartRatio('900719925474099101', BigInt.parse('1801439850948198202')),
      .5,
    );
    expect(chartRatio('0', BigInt.zero), 0);
    expect(chartRatio('-10', BigInt.one), 0);
    expect(chartRatio('10', BigInt.one), 1);
  });
  test(
    'statistics endpoint sends inclusive dates and optional filters',
    () async {
      final auth = FakeAuth('user');
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: auth,
        transport: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/v1/workspaces/one/statistics');
          expect(request.url.queryParameters, {
            'from': '2026-01-01',
            'to': '2026-10-09',
            'accountId': 'cash',
            'currency': 'USD',
          });
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          return http.Response(
            jsonEncode({
              'timezone': 'America/Tegucigalpa',
              'from': '2026-01-01',
              'to': '2026-10-09',
              'totals': [],
              'monthly': [],
              'categories': [],
            }),
            200,
          );
        }),
      );
      final result = await ApiStatisticsRepository(api).statistics('one', {
        'from': '2026-01-01',
        'to': '2026-10-09',
        'accountId': 'cash',
        'currency': 'USD',
      });
      expect(result.timezone, 'America/Tegucigalpa');
      expect(result.totals, isEmpty);
      api.dispose();
      await auth.events.close();
    },
  );
  Future<void> render(
    WidgetTester tester,
    FakeStatistics repository, {
    String key = 'one',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatisticsScreen(
            key: ValueKey(key),
            workspace: space,
            finance: FakeFinance(),
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'viewer sees exact totals, monthly chart and category percentages',
    (tester) async {
      final repository = FakeStatistics();
      await render(tester, repository);
      expect(
        repository.requests.single['from'],
        matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
      );
      await tester.scrollUntilVisible(find.text('Evolución mensual'), 200);
      expect(
        find.text('Ingresos: 9,007,199,254,740,991.01 HNL'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(find.text('100.0 %'), 200);
      expect(find.text('Comida · 1 movimientos: 12.50 HNL'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsWidgets);
    },
  );
  testWidgets('empty report and generic errors can be retried', (tester) async {
    final repository = FakeStatistics()..fail = true;
    await render(tester, repository);
    expect(find.text('No pudimos cargar las estadísticas.'), findsOneWidget);
    expect(find.text('private error'), findsNothing);
    repository.fail = false;
    repository.empty = true;
    await tester.tap(find.text('Consultar'));
    await tester.pumpAndSettle();
    expect(
      find.text('No hay ingresos o gastos en este período.'),
      findsOneWidget,
    );
  });
  testWidgets(
    'changing filters clears stale report and includes currency on query',
    (tester) async {
      final repository = FakeStatistics();
      await render(tester, repository);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is DropdownButtonFormField<String> &&
              widget.decoration.labelText == 'Moneda',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('HNL').last);
      await tester.pumpAndSettle();
      expect(find.text('Evolución mensual'), findsNothing);
      await tester.tap(find.text('Consultar'));
      await tester.pumpAndSettle();
      expect(repository.requests.last['currency'], 'HNL');
    },
  );
  testWidgets('late response from disposed workspace is ignored', (
    tester,
  ) async {
    final previous = FakeStatistics()..pending = Completer<Statistics>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatisticsScreen(
            key: const ValueKey('previous'),
            workspace: space,
            finance: FakeFinance(),
            repository: previous,
          ),
        ),
      ),
    );
    await tester.pump();
    await render(tester, FakeStatistics()..empty = true, key: 'next');
    previous.pending!.complete(report());
    await tester.pumpAndSettle();
    expect(
      find.text('No hay ingresos o gastos en este período.'),
      findsOneWidget,
    );
    expect(find.text('Evolución mensual'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
