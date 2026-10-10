import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/movement_form.dart';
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
  bool fail = false;
  int cancellations = 0;
  String? edited;
  @override
  Future<void> saveMovement(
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
  }

  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    return MovementPage({
      'items': [record(cancelled: cancellations > 0)],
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

Future<void> select(WidgetTester tester, String label, String item) async {
  await tester.tap(
    find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == label,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'income requires a positive amount and category of the same kind',
    (tester) async {
      final repository = FakeMovements();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MovementForm(
              workspace: space,
              repository: repository,
              accounts: accounts,
              categories: categories,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await select(tester, 'Tipo', 'Ingreso');
      await select(tester, 'Cuenta', 'cash · HNL');
      await select(tester, 'Categoría', 'Salario');
      await tester.enterText(find.byType(TextField).first, '-1');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves, isEmpty);
      expect(find.text('El importe debe ser mayor que cero.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '100.01');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['amountMinor'], '10001');
      expect(repository.saves.single['kind'], 'income');
      expect(repository.saves.single['categoryId'], 'salary');
    },
  );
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
      });
      expect(page.items.single.entries.single['amount_minor'], '-1250');
      expect(requests.first.url.queryParameters, containsPair('limit', '25'));
      expect(requests.first.url.queryParameters, containsPair('offset', '25'));
      await repository.saveMovement('ws', {
        'operationId': 'stable',
        'amountMinor': '1250',
      });
      await repository.saveMovement('ws', {
        'amountMinor': '1300',
      }, id: 'movement');
      await repository.cancelMovement('ws', 'movement');
      await repository.revisions('ws', 'movement');
      expect(requests.map((r) => r.method).toList(), [
        'GET',
        'POST',
        'PATCH',
        'POST',
        'GET',
      ]);
      expect(jsonDecode(requests[1].body)['operationId'], 'stable');
      expect(requests[3].url.path, endsWith('/movement/cancel'));
      expect(requests[4].url.path, endsWith('/movement/revisions'));
      api.dispose();
      await auth.events.close();
    },
  );

  Future<void> form(
    WidgetTester tester,
    FakeMovements repository, {
    Movement? movement,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => MovementForm(
                  workspace: space,
                  repository: repository,
                  accounts: accounts,
                  categories: categories,
                  movement: movement,
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'expense validation and uncertain retry retain operation and exact payload',
    (tester) async {
      final repository = FakeMovements()..fail = true;
      await form(tester, repository);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves, isEmpty);
      await select(tester, 'Cuenta', 'cash · HNL');
      await select(tester, 'Categoría', 'Comida');
      await tester.enterText(find.byType(TextField).first, '12,50');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['amountMinor'], '1250');
      expect(find.text('Respuesta incierta'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).enabled,
        isFalse,
      );
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(repository.saves[1], repository.saves[0]);
      expect(find.text('Nuevo movimiento'), findsNothing);
    },
  );
  testWidgets(
    'transfer only offers a different active account with same currency',
    (tester) async {
      final repository = FakeMovements();
      await form(tester, repository);
      await select(tester, 'Tipo', 'Transferencia');
      await select(tester, 'Cuenta', 'cash · HNL');
      await select(tester, 'Destino', 'bank');
      await tester.enterText(find.byType(TextField).first, '5');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['destinationAccountId'], 'bank');
      expect(repository.saves.single.containsKey('categoryId'), isFalse);
      expect(repository.saves.single['kind'], 'transfer');
    },
  );
  testWidgets(
    'correction preserves kind, original amount and omits creation operation',
    (tester) async {
      final repository = FakeMovements();
      await form(tester, repository, movement: Movement(record()));
      expect(find.text('Tipo'), findsNothing);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.edited, 'movement');
      expect(repository.saves.single['amountMinor'], '1250');
      expect(repository.saves.single.containsKey('operationId'), isFalse);
    },
  );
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
      final initial = repository.filters.length;
      expect(initial, greaterThan(1));
      expect(initial, lessThan(26));
      expect(repository.filters[1]['offset'], '1');
      // Al desplazarse hasta el final se piden las que faltan, sin repetir.
      for (var i = 0; i < 40; i++) {
        if (find.text('26 movimientos en total').evaluate().isNotEmpty) break;
        await tester.fling(find.byType(ListView), const Offset(0, -4000), 4000);
        await tester.pumpAndSettle();
      }
      expect(repository.filters.last['offset'], '25');
      expect(repository.filters.length, 26);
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
    expect(find.textContaining('Anulado'), findsWidgets);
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
