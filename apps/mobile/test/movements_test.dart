import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

Map<String, dynamic> record({
  bool cancelled = false,
  String kind = 'expense',
}) => {
  'id': 'movement',
  'kind': kind,
  'category_id': 'food',
  'category_name': 'Comida',
  'occurred_at': '2026-10-09T12:00:00Z',
  'note': 'Almuerzo',
  'deleted_at': cancelled ? '2026-10-10T00:00:00Z' : null,
  'entries': [
    {
      'account_id': 'cash',
      'account_name': 'Efectivo',
      'currency': 'HNL',
      'amount_minor': '-1250',
    },
  ],
};

class FakeMovements implements MovementRepository {
  final saves = <Map<String, Object?>>[];
  final filters = <Map<String, String>>[];

  /// Lo que se ha pedido para la lista, sin los totales del mes (que piden un
  /// solo movimiento).
  List<Map<String, String>> get pages =>
      filters.where((query) => query['limit'] != '1').toList();
  bool fail = false;
  int cancellations = 0, restores = 0;
  String? edited;

  /// Lo que el «servidor» sugiere por «tipo|categoría» (en una transferencia
  /// la categoría va vacía). Sin dato, responde como un servidor antiguo (404)
  /// y la hoja recurre a los movimientos recientes.
  Map<String, List<String>>? serverNotes;
  final suggestionCalls = <(String kind, String? categoryId)>[];
  @override
  Future<List<String>> noteSuggestions(
    String workspace, {
    required String kind,
    String? categoryId,
  }) async {
    suggestionCalls.add((kind, categoryId));
    final notes = serverNotes;
    if (notes == null) {
      throw const ApiException('No encontrado', status: 404);
    }
    return notes['$kind|${categoryId ?? ''}'] ?? const [];
  }

  @override
  Future<String?> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  }) async {
    saves.add(Map.of(data));
    edited = id;
    if (fail) {
      fail = false;
      throw const ApiException('Respuesta incierta', status: 503);
    }
    return id ?? 'saved-${saves.length}';
  }

  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    // Cada página trae el suyo; el primero se llama igual que en [record].
    final offset = int.parse(query['offset'] ?? '0');
    return MovementPage({
      'items': [
        record(cancelled: cancellations > restores)
          ..['id'] = offset == 0 ? 'movement' : 'movement-$offset',
      ],
      'total': 26,
      'summary': [
        {'currency': 'HNL', 'income_minor': '0', 'expense_minor': '1250'},
      ],
    });
  }

  @override
  Future<void> cancelMovement(String workspace, String id) async {
    cancellations++;
  }

  @override
  Future<void> restoreMovement(String workspace, String id) async {
    restores++;
  }

  @override
  Future<List<Map<String, dynamic>>> revisions(
    String workspace,
    String id,
  ) async => [];
}

final accounts = [
  for (final (id, currency, archived) in [
    ('cash', 'HNL', false),
    ('bank', 'HNL', false),
    ('usd', 'USD', false),
    ('old', 'HNL', true),
  ])
    Account(
      id: id,
      name: id,
      currency: currency,
      balance: BigInt.zero,
      included: true,
      archived: archived,
    ),
];
const categories = [
  Category(
    id: 'salary',
    name: 'Salario',
    kind: 'income',
    color: null,
    icon: null,
    archived: false,
  ),
  Category(
    id: 'food',
    name: 'Comida',
    kind: 'expense',
    color: null,
    icon: null,
    archived: false,
  ),
];
const space = Workspace(
  id: 'ws',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);

void main() {
  test(
    'movement HTTP contract includes filters, save, cancel and revisions',
    () async {
      final auth = FakeAuth('user');
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: auth,
        transport: MockClient((request) async {
          requests.add(request);
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          final Object response = request.url.path.endsWith('/revisions')
              ? []
              : request.method == 'GET'
              ? {
                  'items': [record()],
                  'total': 1,
                  'summary': [],
                }
              : record();
          return http.Response(jsonEncode(response), 200);
        }),
      );
      final repository = ApiMovementRepository(api);
      final page = await repository.movements('ws', {
        'offset': '25',
        'kind': 'expense',
        'includeCancelled': 'true',
        'q': 'peña',
      });
      expect(page.items.single.entries.single['amount_minor'], '-1250');
      expect(requests.first.url.queryParameters, containsPair('limit', '25'));
      expect(requests.first.url.queryParameters, containsPair('offset', '25'));
      expect(requests.first.url.queryParameters, containsPair('q', 'peña'));
      await repository.saveMovement('ws', {
        'operationId': 'stable',
        'amountMinor': '1250',
      });
      await repository.saveMovement('ws', {
        'amountMinor': '1300',
      }, id: 'movement');
      await repository.cancelMovement('ws', 'movement');
      await repository.restoreMovement('ws', 'movement');
      await repository.revisions('ws', 'movement');
      expect(requests.map((r) => r.method).toList(), [
        'GET',
        'POST',
        'PATCH',
        'POST',
        'POST',
        'GET',
      ]);
      expect(jsonDecode(requests[1].body)['operationId'], 'stable');
      expect(requests[3].url.path, endsWith('/movement/cancel'));
      expect(requests[4].url.path, endsWith('/movement/restore'));
      expect(requests[5].url.path, endsWith('/movement/revisions'));
      api.dispose();
      await auth.events.close();
    },
  );

  test('note suggestions HTTP contract sends the kind and category', () async {
    final auth = FakeAuth('user');
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'http://localhost/api/v1',
      auth: auth,
      transport: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'items': [
              {'note': 'Netflix', 'uses': 3, 'last_used_at': '2026-10-10'},
              {'note': 'Spotify', 'uses': 2, 'last_used_at': '2026-10-20'},
            ],
          }),
          200,
        );
      }),
    );
    final repository = ApiMovementRepository(api);
    expect(
      await repository.noteSuggestions('ws', kind: 'expense', categoryId: 'c1'),
      ['Netflix', 'Spotify'],
    );
    expect(requests.single.method, 'GET');
    expect(
      requests.single.url.path,
      endsWith('/ws/transactions/note-suggestions'),
    );
    expect(requests.single.url.queryParameters, {
      'kind': 'expense',
      'categoryId': 'c1',
    });
    // Una transferencia no manda categoría.
    await repository.noteSuggestions('ws', kind: 'transfer');
    expect(requests.last.url.queryParameters, {'kind': 'transfer'});
    api.dispose();
    await auth.events.close();
  });

  testWidgets(
    'viewer can read, keeps loading pages while the list is short, and cannot write',
    (tester) async {
      final repository = FakeMovements();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MovementsScreen(
              workspace: const Workspace(
                id: 'ws',
                name: 'Personal',
                currency: 'HNL',
                role: 'viewer',
              ),
              finance: FakeFinance(),
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nuevo movimiento'), findsNothing);
      // Cada página trae un solo registro y el total es 26. Al abrir se piden
      // las necesarias para llenar la pantalla, no todas.
      final initial = repository.pages.length;
      expect(initial, greaterThan(1));
      expect(initial, lessThan(26));
      expect(repository.pages[1]['offset'], '1');
      // Al desplazarse hasta el final se piden las que faltan, sin repetir.
      for (var i = 0; i < 40; i++) {
        if (find.text('26 movimientos en total').evaluate().isNotEmpty) break;
        await tester.fling(find.byType(ListView), const Offset(0, -4000), 4000);
        await tester.pumpAndSettle();
      }
      expect(repository.pages.last['offset'], '25');
      expect(repository.pages.length, 26);
      expect(find.text('26 movimientos en total'), findsOneWidget);
      await tester.fling(find.byType(ListView), const Offset(0, 4000), 4000);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Almuerzo').first);
      await tester.pumpAndSettle();
      expect(find.text('Cambios'), findsOneWidget);
      expect(find.text('Corregir'), findsNothing);
      expect(find.text('Anular'), findsNothing);
    },
  );
  testWidgets('cancellation requires confirmation and refreshes history', (
    tester,
  ) async {
    final repository = FakeMovements();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovementsScreen(
            workspace: space,
            finance: FakeFinance(),
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Almuerzo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(repository.cancellations, 0);
    await tester.tap(find.text('Almuerzo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anular').last);
    await tester.pumpAndSettle();
    expect(repository.cancellations, 1);
    expect(find.textContaining(' · Anulado'), findsWidgets);
  });

  testWidgets('cancelling gives a firm tap; backing out does not', (
    tester,
  ) async {
    final vibrations = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        vibrations.add(call.arguments as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovementsScreen(
            workspace: space,
            finance: FakeFinance(),
            repository: FakeMovements(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Almuerzo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(vibrations, isEmpty);
    await tester.tap(find.text('Almuerzo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anular').last);
    await tester.pumpAndSettle();
    expect(vibrations, ['HapticFeedbackType.heavyImpact']);
  });
}
