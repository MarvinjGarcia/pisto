import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'widget_test.dart' show FakeAuth;

void main() {
  test('retries transient reads only, never writes', () async {
    final auth = FakeAuth('user');
    var calls = 0;
    final api = ApiClient(
      baseUrl: 'https://example.test',
      auth: auth,
      transport: MockClient((_) async {
        calls++;
        return http.Response('{}', calls == 1 ? 503 : 200);
      }),
    );
    await api.get('/me');
    expect(calls, 2);
    calls = 0;
    await expectLater(
      api.request('POST', '/transactions'),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 1);
    api.dispose();
    await auth.events.close();
  });
  test(
    'catalog endpoints send JSON POST/PATCH and retain backend icon keys',
    () async {
      final auth = FakeAuth('user');
      final requests = <http.Request>[];
      final account = {
        'id': 'a',
        'name': 'Cash',
        'kind': 'cash',
        'currency': 'HNL',
        'balance_minor': '500',
        'include_in_total': true,
        'archived_at': null,
      };
      final category = {
        'id': 'c',
        'name': 'Food',
        'kind': 'expense',
        'color': '#18864b',
        'icon': 'utensils',
        'archived_at': null,
      };
      final api = ApiClient(
        baseUrl: 'http://localhost:3000/api/v1',
        auth: auth,
        transport: MockClient((request) async {
          requests.add(request);
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          if (request.method != 'GET') {
            expect(
              request.headers['content-type'],
              contains('application/json'),
            );
          }
          final value = request.url.path.contains('categories')
              ? category
              : account;
          return http.Response(
            jsonEncode(request.method == 'GET' ? [value] : value),
            request.method == 'POST' ? 201 : 200,
          );
        }),
      );
      final repository = ApiFinanceRepository(api);
      await repository.saveAccount('ws', {
        'operationId': 'stable',
        'name': 'Cash',
        'kind': 'cash',
        'currency': 'HNL',
        'openingBalanceMinor': '-500',
        'includeInTotal': true,
      });
      await repository.saveAccount('ws', {
        'name': 'Cash',
        'kind': 'cash',
        'includeInTotal': false,
      }, id: 'a');
      await repository.archiveAccount('ws', 'a', true);
      expect((await repository.categories('ws')).single.icon, 'utensils');
      await repository.saveCategory('ws', {
        'operationId': 'stable',
        'kind': 'expense',
        'name': 'Food',
        'color': '#18864b',
        'icon': 'utensils',
      });
      await repository.saveCategory('ws', {
        'name': 'Food',
        'color': '#18864b',
        'icon': 'utensils',
      }, id: 'c');
      await repository.archiveCategory('ws', 'c', false);
      expect(requests.map((r) => '${r.method} ${r.url.path}').toList(), [
        'POST /api/v1/workspaces/ws/accounts',
        'PATCH /api/v1/workspaces/ws/accounts/a',
        'PATCH /api/v1/workspaces/ws/accounts/a/archive',
        'GET /api/v1/workspaces/ws/categories',
        'POST /api/v1/workspaces/ws/categories',
        'PATCH /api/v1/workspaces/ws/categories/c',
        'PATCH /api/v1/workspaces/ws/categories/c/archive',
      ]);
      expect(jsonDecode(requests[0].body)['openingBalanceMinor'], '-500');
      expect(jsonDecode(requests[2].body), {'archived': true});
      expect(jsonDecode(requests[6].body), {'archived': false});
      api.dispose();
      await auth.events.close();
    },
  );
  test(
    'sends bearer token, reads contracts and requests archived balances too',
    () async {
      final auth = FakeAuth('user');
      final api = ApiClient(
        baseUrl: 'http://localhost:3000/api/v1/',
        auth: auth,
        transport: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          expect(request.url.path, '/api/v1/workspaces/ws/accounts');
          expect(request.url.queryParameters['status'], 'all');
          return http.Response(
            jsonEncode([
              {
                'id': 'a',
                'name': 'Cash',
                'currency': 'HNL',
                'balance_minor': '12345',
                'include_in_total': true,
                'archived_at': null,
              },
            ]),
            200,
          );
        }),
      );
      final accounts = await ApiFinanceRepository(api).accounts('ws');
      expect(accounts.single.balance, BigInt.from(12345));
      api.dispose();
      await auth.events.close();
    },
  );
  test('sanitizes HTTP failures and malformed responses', () async {
    final auth = FakeAuth('user');
    for (final status in [400, 401, 403, 404, 409, 500, 200]) {
      final api = ApiClient(
        baseUrl: 'http://localhost:3000',
        auth: auth,
        transport: MockClient(
          (_) async => http.Response('SECRET_INTERNAL_DETAILS', status),
        ),
      );
      await expectLater(
        api.get('/me'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message.contains('SECRET'),
            'no private details',
            false,
          ),
        ),
      );
      api.dispose();
    }
    await auth.events.close();
  });
}
