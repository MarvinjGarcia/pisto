import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/api/response_snapshot.dart';
import 'package:money_manager/core/api/server_warmup.dart';
import 'package:money_manager/core/brand/junta_pisto.dart';
import 'package:money_manager/core/brand/pisto_loading.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/waking.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeAuth;

const _workspace = Workspace(
  id: 'w1',
  name: 'Casa',
  currency: 'HNL',
  role: 'owner',
);

Map<String, Object?> _account(int balance) => {
  'id': 'a1',
  'name': 'Ahorro',
  'currency': 'HNL',
  'balance_minor': balance,
  'include_in_total': true,
  'archived_at': null,
};

void main() {
  tearDown(() => ResponseSnapshot.active = null);

  group('snapshot', () {
    test('keeps only the startup reads, per person', () async {
      final storage = MemorySnapshotStorage();
      final snapshot = ResponseSnapshot(storage);
      await snapshot.bind('ana');
      snapshot.keep('/me', {'workspaces': []});
      snapshot.keep('/workspaces/w1/accounts?status=all', [_account(5)]);
      snapshot.keep('/workspaces/w1/transactions?limit=25&offset=0', {});
      snapshot.keep('/workspaces/w1/balance-series?from=x', {});
      expect(snapshot.peek('/me'), isNotNull);
      expect(snapshot.peek('/workspaces/w1/accounts?status=all'), isNotNull);
      expect(
        snapshot.peek('/workspaces/w1/transactions?limit=25&offset=0'),
        isNull,
      );
      expect(snapshot.peek('/workspaces/w1/balance-series?from=x'), isNull);

      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(storage.values.keys, ['money-manager.snapshot.ana']);
      expect(storage.values.values.single, isNot(contains('balance-series')));

      // Al cerrar sesión se borra la copia de quien salió.
      await snapshot.bind(null);
      expect(storage.values, isEmpty);
      expect(snapshot.peek('/me'), isNull);
    });

    test('the month summary of an earlier day stands in for today', () async {
      final snapshot = ResponseSnapshot(MemorySnapshotStorage());
      await snapshot.bind('ana');
      const base = '/workspaces/w1/statistics';
      snapshot.keep('$base?from=2026-11-01&to=2026-11-12&granularity=month', 1);
      snapshot.keep('$base?from=2026-11-01&to=2026-11-13&granularity=month', 2);
      expect(
        snapshot.peek('$base?from=2026-11-01&to=2026-11-14&granularity=month'),
        2,
      );
      // De otro mes no: diría cifras que no son de este.
      expect(
        snapshot.peek('$base?from=2026-12-01&to=2026-12-02&granularity=month'),
        isNull,
      );
    });

    test('keeps this month of each account, and only this one', () async {
      final snapshot = ResponseSnapshot(MemorySnapshotStorage());
      await snapshot.bind('ana');
      String month(String account, String from) =>
          '/workspaces/w1/transactions?limit=1&offset=0&includeCancelled=false'
          '&accountId=$account&from=$from';
      snapshot.keep(month('cash', '2026-11-01'), 1);
      snapshot.keep(month('bank', '2026-11-01'), 2);
      snapshot.keep(month('cash', '2026-12-01'), 3);
      expect(snapshot.peek(month('cash', '2026-12-01')), 3);
      expect(snapshot.peek(month('cash', '2026-11-01')), isNull);
      expect(snapshot.peek(month('bank', '2026-11-01')), 2);
    });

    test('a read inside fromSnapshot never touches the network', () async {
      var requests = 0;
      final snapshot = ResponseSnapshot.active = ResponseSnapshot(
        MemorySnapshotStorage(),
      );
      await snapshot.bind('ana');
      final api = ApiClient(
        baseUrl: 'https://example.test',
        auth: FakeAuth('ana'),
        snapshot: snapshot,
        transport: MockClient((_) async {
          requests++;
          return http.Response(jsonEncode([_account(1200)]), 200);
        }),
      );
      final finance = ApiFinanceRepository(api);
      expect(await fromSnapshot(() => finance.accounts('w1')), isNull);
      expect(requests, 0);

      await finance.accounts('w1');
      expect(requests, 1);
      final copy = await fromSnapshot(() => finance.accounts('w1'));
      expect(copy!.single.balance, BigInt.from(1200));
      expect(requests, 1);
    });
  });

  group('warmup', () {
    test('pings health without a session and reads the estimate', () async {
      SharedPreferences.setMockInitialValues({
        'money-manager.server-wake-ms': ['30000', '50000'],
      });
      final seen = <http.Request>[];
      final warmup = ServerWarmup(
        transport: MockClient((request) async {
          seen.add(request);
          return http.Response('{"status":"ok"}', 200);
        }),
      );
      warmup.start('https://example.test/api/v1/');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seen.single.url.toString(), 'https://example.test/api/v1/health');
      expect(seen.single.headers.containsKey('Authorization'), isFalse);
      expect(warmup.awake, isTrue);
      expect(warmup.estimate, const Duration(seconds: 40));
    });
  });

  group('waiting screen', () {
    Future<void> pump(WidgetTester tester, ServerWarmup warmup) =>
        tester.pumpWidget(
          MaterialApp(
            theme: pistoTheme(Brightness.light),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: PistoLoadingView(slow: true, warmup: warmup),
              ),
            ),
          ),
        );

    testWidgets('says how long is left, then that it is almost ready', (
      tester,
    ) async {
      final warmup = ServerWarmup()..estimate = const Duration(seconds: 38);
      await pump(tester, warmup);
      expect(find.text(WakingText.asleep), findsOneWidget);
      expect(find.text('Listo en unos 40 segundos'), findsOneWidget);
      double? progress() => tester.widget<WaitBar>(find.byType(WaitBar)).value;
      expect(progress(), lessThan(.1));
      warmup.markAwake();
      await tester.pumpAndSettle();
      expect(find.text(WakingText.awake), findsOneWidget);
      expect(find.text('Abriendo tu billetera…'), findsOneWidget);
      expect(progress(), 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the mascot sleeps on the cards and the games wait for a tap', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final warmup = ServerWarmup();
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(body: PistoLoadingView(slow: true, warmup: warmup)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final mascot = find.byType(PistoMascot);
      expect(tester.widget<PistoMascot>(mascot).pose, MascotPose.sleep);
      final cards = tester.getRect(find.byType(PeekingCards));
      expect(tester.getRect(mascot).width, greaterThan(180));
      expect(tester.getRect(mascot).bottom, closeTo(cards.top, 12));
      // Ni el aviso ni el botón quedan debajo de la mascota.
      final play = find.text('Jugar mientras');
      expect(
        tester.getRect(play).bottom,
        lessThan(tester.getRect(mascot).top + 40),
      );
      expect(find.byType(JuntaPistoGame), findsNothing);
      await tester.tap(play);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(JuntaPistoGame), findsOneWidget);
      expect(find.text(WakingText.asleep), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      JuntaPistoModel.resetSession();
    });

    testWidgets('the entrance plays once, then waits still and quiet', (
      tester,
    ) async {
      PistoBrandIntro.resetEntry();
      // El mismo tema en las dos pantallas: que no se anime el cambio de tema.
      final theme = pistoTheme(Brightness.dark, season: 'navidad');
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(child: PistoBrandIntro(loading: false)),
          ),
        ),
      );
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Pisto'), findsOneWidget);
      // Una pantalla nueva no repite la entrada.
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(
              child: PistoBrandIntro(key: ValueKey(2), loading: false),
            ),
          ),
        ),
      );
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('Home opens with the last copy and says so when it fails', (
    tester,
  ) async {
    final snapshot = ResponseSnapshot.active = ResponseSnapshot(
      MemorySnapshotStorage(),
    );
    await snapshot.bind('ana');
    snapshot.keep('/workspaces/w1/accounts?status=all', [_account(250000)]);
    // El servidor aún no contesta.
    final server = Completer<http.Response>();
    final api = ApiClient(
      baseUrl: 'https://example.test',
      auth: FakeAuth('ana'),
      snapshot: snapshot,
      transport: MockClient((_) => server.future),
    );
    final privacy = PrivacyController(MemoryUsageStore());
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: PrivacyScope(
          controller: privacy,
          child: Scaffold(
            body: HomeScreen(
              workspace: _workspace,
              finance: ApiFinanceRepository(api),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('2,500.00'), findsWidgets);
    server.complete(http.Response('', 503));
    await tester.pumpAndSettle();
    expect(find.text(WakingText.failed), findsOneWidget);
    expect(find.text('Ves lo último que guardamos'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.textContaining('2,500.00'), findsWidgets);
  });
}
