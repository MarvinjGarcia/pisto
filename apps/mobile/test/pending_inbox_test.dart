import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/title_bar.dart';
import 'package:money_manager/features/inbox/inbox_repository.dart';
import 'package:money_manager/features/inbox/pending_screen.dart';

import 'batch_add_test.dart' show BatchFinance;
import 'movements_test.dart' show FakeMovements, space;
import 'widget_test.dart' show FakeAuth;

Map<String, dynamic> notice(
  String id, {
  String description = 'Gasolina Puma',
  String amount = '80000',
  String kind = 'expense',
  String provider = 'bac',
  String? instrument = '1234',
  String? account,
  Map<String, dynamic>? duplicate,
  String occurred = '2026-12-13T16:32:03.000Z',
}) => {
  'id': id,
  'provider': provider,
  'kind': kind,
  'amount_minor': amount,
  'currency': 'HNL',
  'occurred_at': occurred,
  'description': description,
  'instrument': instrument,
  'counterpart': null,
  'reference': null,
  'status': 'pending',
  'received_at': occurred,
  'suggested_account_id': account,
  'duplicate': duplicate,
  'related_id': null,
};

class FakeInbox implements InboxRepository {
  FakeInbox(List<Map<String, dynamic>> items, {this.withKeys = true})
    : items = [for (final item in items) PendingMovement(item)];
  List<PendingMovement> items;
  bool withKeys;
  final confirmed = <String, Map<String, Object?>>{};
  final discarded = <String>[], restored = <String>[];
  final created = <String>[];

  @override
  Future<List<PendingMovement>> pending(String workspace) async =>
      List.of(items);
  @override
  Future<void> confirm(
    String workspace,
    String id,
    Map<String, Object?> data,
  ) async {
    confirmed[id] = data;
    items.removeWhere((i) => i.id == id);
  }

  @override
  Future<void> discard(String workspace, String id) async => discarded.add(id);
  @override
  Future<void> restore(String workspace, String id) async => restored.add(id);
  @override
  Future<List<NoticeKey>> keys(String workspace) async => [
    if (withKeys || created.isNotEmpty)
      NoticeKey({
        'id': 'k1',
        'hint': 'Ab12',
        'created_at': '2026-12-13T10:00:00Z',
        'last_used_at': null,
      }),
  ];
  @override
  Future<String> createKey(String workspace) async {
    created.add('pisto_nk_${'x' * 39}Ab12');
    return created.last;
  }

  @override
  Future<void> revokeKey(String workspace, String id) async {}
}

void main() {
  final now = DateTime(2026, 12, 13, 18, 30);

  Future<void> open(WidgetTester tester, FakeInbox inbox) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PistoPage(
          child: PendingScreen(
            workspace: space,
            finance: BatchFinance(),
            inbox: inbox,
            movements: FakeMovements(),
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('confirms the ready notices at once, leaving doubtful ones', (
    tester,
  ) async {
    final inbox = FakeInbox([
      notice('a', account: 'bank'),
      notice(
        'b',
        description: 'Super La Colonia',
        amount: '45050',
        account: 'bank',
        duplicate: {
          'id': 'm1',
          'note': 'Súper',
          'occurred_at': '2026-12-13T15:00:00Z',
        },
      ),
    ]);
    await open(tester, inbox);

    expect(find.text('Por confirmar'), findsOneWidget);
    expect(find.text('Gasolina Puma'), findsOneWidget);
    expect(find.textContaining('BAC ••1234'), findsNWidgets(2));
    expect(find.textContaining('Gasolina · sugerida'), findsOneWidget);
    expect(find.textContaining('¿Ya lo anotaste?'), findsOneWidget);

    await tester.tap(find.text('Confirmar 1 listo'));
    await tester.pumpAndSettle();
    expect(inbox.confirmed.keys, ['a']);
    expect(inbox.confirmed['a'], {
      'kind': 'expense',
      'accountId': 'bank',
      'categoryId': 'fuel',
      'amountMinor': '80000',
      'occurredAt': '2026-12-13T16:32:03.000Z',
      'note': 'Gasolina Puma',
    });
    expect(find.text('Gasolina Puma'), findsNothing);
    expect(find.text('Super La Colonia'), findsOneWidget);
    expect(find.text('1 movimiento guardado'), findsOneWidget);
  });

  testWidgets('choosing the account once fills the same card everywhere', (
    tester,
  ) async {
    final inbox = FakeInbox([
      notice('a', description: 'Pollo Frito'),
      notice('b', description: 'Gasolina Shell', amount: '30000'),
      notice('c', provider: 'ficohsa', instrument: '9999'),
    ]);
    await open(tester, inbox);
    expect(find.textContaining('Elige la cuenta'), findsNWidgets(3));

    await tester.tap(find.text('Pollo Frito'));
    await tester.pumpAndSettle();
    expect(find.text('Aviso de BAC ••1234'), findsOneWidget);
    await tester.tap(find.text('cash').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar categoría'),
      'Comida',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comida').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(inbox.confirmed['a']?['accountId'], 'cash');
    expect(inbox.confirmed['a']?['categoryId'], 'food');
    // La otra compra con la misma tarjeta ya tiene cuenta; la de Ficohsa no.
    expect(find.textContaining('Elige la cuenta'), findsOneWidget);
    expect(find.text('Confirmar 1 listo'), findsOneWidget);
  });

  testWidgets('discarding can be undone', (tester) async {
    final inbox = FakeInbox([notice('a', account: 'bank')]);
    await open(tester, inbox);
    await tester.tap(find.text('Gasolina Puma'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(inbox.discarded, ['a']);
    expect(find.text('Gasolina Puma'), findsNothing);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(inbox.restored, ['a']);
    expect(find.text('Gasolina Puma'), findsOneWidget);
  });

  testWidgets('without a key it invites to connect and shows the key once', (
    tester,
  ) async {
    final inbox = FakeInbox([], withKeys: false);
    await open(tester, inbox);
    expect(find.text('Conecta los avisos de tu banco'), findsOneWidget);
    await tester.tap(find.text('Conectar avisos'));
    await tester.pumpAndSettle();
    expect(find.text('Avisos del banco'), findsOneWidget);
    await tester.tap(find.text('Crear llave'));
    await tester.pumpAndSettle();
    expect(find.text(inbox.created.single), findsOneWidget);
    expect(find.text('Llave …Ab12'), findsOneWidget);
  });

  testWidgets('the home banner counts pending notices and hides when none', (
    tester,
  ) async {
    var items = [notice('a'), notice('b', amount: '1000')];
    var taps = 0;
    final refresh = ValueNotifier(0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PendingBanner(
            load: () async => [for (final i in items) PendingMovement(i)],
            refresh: refresh,
            onTap: () => taps++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 movimientos por confirmar'), findsOneWidget);
    expect(find.textContaining('L 810.00 en gastos'), findsOneWidget);
    await tester.tap(find.text('2 movimientos por confirmar'));
    expect(taps, 1);
    items = [];
    refresh.value++;
    await tester.pumpAndSettle();
    expect(find.textContaining('por confirmar'), findsNothing);
  });

  testWidgets('the home banner hides its amount like the rest of Home', (
    tester,
  ) async {
    final privacy = PrivacyController(MemoryUsageStore());
    addTearDown(privacy.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PrivacyScope(
          controller: privacy,
          child: Scaffold(
            body: PendingBanner(
              load: () async => [PendingMovement(notice('a'))],
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('L 800.00'), findsOneWidget);
    // El ojo tapa los saldos, y con ellos lo que suman los avisos.
    privacy.setHideTotals(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('800'), findsNothing);
    expect(find.textContaining('por confirmar'), findsOneWidget);
    // Y también con los importes ocultos en toda la app.
    privacy.setHideTotals(false);
    privacy.setHideAmounts(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('800'), findsNothing);
  });

  test('inbox HTTP contract', () async {
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'http://localhost/api/v1',
      auth: FakeAuth('user'),
      transport: MockClient((request) async {
        requests.add(request);
        final body = switch (request.url.path) {
          '/api/v1/workspaces/ws/pending-movements' => {
            'items': [notice('a')],
          },
          '/api/v1/workspaces/ws/notice-keys' when request.method == 'POST' => {
            'id': 'k',
            'key': 'pisto_nk_abc',
            'hint': '_abc',
          },
          '/api/v1/workspaces/ws/notice-keys' => {'items': <Object>[]},
          _ => {'ok': true},
        };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final repository = ApiInboxRepository(api);
    final items = await repository.pending('ws');
    expect(items.single.source, 'BAC ••1234');
    expect(items.single.amountMinor, BigInt.from(80000));
    await repository.confirm('ws', 'a', {'kind': 'expense'});
    await repository.discard('ws', 'a');
    await repository.restore('ws', 'a');
    expect(await repository.createKey('ws'), 'pisto_nk_abc');
    await repository.revokeKey('ws', 'k');
    expect(
      [for (final r in requests) '${r.method} ${r.url.path}'],
      [
        'GET /api/v1/workspaces/ws/pending-movements',
        'POST /api/v1/workspaces/ws/pending-movements/a/confirm',
        'POST /api/v1/workspaces/ws/pending-movements/a/discard',
        'POST /api/v1/workspaces/ws/pending-movements/a/restore',
        'POST /api/v1/workspaces/ws/notice-keys',
        'POST /api/v1/workspaces/ws/notice-keys/k/revoke',
      ],
    );
    expect(jsonDecode(requests[1].body), {'kind': 'expense'});
  });
}
