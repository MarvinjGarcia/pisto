import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/api/response_snapshot.dart';
import 'package:money_manager/core/api/server_warmup.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/pisto_refresh.dart';
import 'package:money_manager/core/widgets/waking.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/home/home_wait.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeAuth;

import 'package:money_manager/core/motion/skeleton.dart';

const _workspace = Workspace(
  id: 'w1',
  name: 'Casa',
  currency: 'HNL',
  role: 'owner',
);

/// Sin nada que esperar no mide nada: la lista lo da por oculto.
final _card = find.byType(HomeWaitCard, skipOffstage: false);

/// Cierra la espera al quitarse, como hace la app.
class _Host extends StatefulWidget {
  const _Host({required this.wait, required this.child});
  final HomeWait wait;
  final Widget child;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  void dispose() {
    widget.wait.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MascotStore.instance.reset();
  });

  group('what the wait is about', () {
    testWidgets('asleep, then it yawns while data arrives, cheers and leaves', (
      tester,
    ) async {
      final warmup = ServerWarmup();
      final wait = HomeWait(warmup);
      expect(wait.stage, WaitStage.none);
      expect(wait.onScreen, isFalse);

      wait.home(loading: true, failed: false, saved: true);
      warmup.markSleeping();
      expect(wait.stage, WaitStage.asleep);
      expect(wait.onScreen, isTrue);

      warmup.markAwake();
      expect(wait.stage, WaitStage.waking);
      await tester.pump(const Duration(seconds: 3));
      expect(wait.stage, WaitStage.waking, reason: 'aún faltan los datos');
      wait.home(loading: false, failed: false, saved: false);
      expect(wait.stage, WaitStage.ready);
      expect(wait.progress, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(wait.stage, WaitStage.none);
      expect(wait.shown, isFalse);
      wait.dispose();
    });

    testWidgets('data that was already there still leaves time for the yawn', (
      tester,
    ) async {
      final warmup = ServerWarmup()..markSleeping();
      final wait = HomeWait(warmup);
      warmup.markAwake();
      await tester.pump(const Duration(milliseconds: 500));
      expect(wait.stage, WaitStage.waking);
      await tester.pump(const Duration(seconds: 1));
      expect(wait.stage, WaitStage.ready);
      wait.dispose();
    });

    testWidgets('a failure stays until a retry works', (tester) async {
      final warmup = ServerWarmup()..markAwake();
      final wait = HomeWait(warmup)
        ..home(loading: false, failed: true, saved: true);
      expect(wait.stage, WaitStage.offline);
      expect(wait.answered, isFalse);

      // Aunque falle al instante, se ve que se intentó.
      wait
        ..retry()
        ..home(loading: true, failed: false, saved: true)
        ..home(loading: false, failed: true, saved: true, answered: true);
      expect(wait.stage, WaitStage.looking);
      await tester.pump(const Duration(seconds: 1));
      expect(wait.stage, WaitStage.offline);
      expect(wait.answered, isTrue, reason: 'contestó con un error');

      wait
        ..retry()
        ..home(loading: true, failed: false, saved: true);
      await tester.pump(const Duration(seconds: 1));
      expect(wait.stage, WaitStage.looking);
      wait.home(loading: false, failed: false, saved: false);
      expect(wait.stage, WaitStage.ready);
      wait.dispose();
    });

    testWidgets('a slow network with the saved copy says it after a while', (
      tester,
    ) async {
      final wait = HomeWait(ServerWarmup()..markAwake())
        ..home(loading: true, failed: false, saved: true);
      await tester.pump(const Duration(seconds: 2));
      expect(wait.stage, WaitStage.none);
      await tester.pump(const Duration(seconds: 1));
      expect(wait.stage, WaitStage.looking);
      wait.dispose();
    });

    testWidgets('the card comes and goes only in sight', (tester) async {
      final warmup = ServerWarmup();
      final wait = HomeWait(warmup)..scrolled(400);
      warmup.markSleeping();
      expect(wait.stage, WaitStage.asleep);
      expect(wait.shown, isFalse, reason: 'lo que se lee no se empuja');
      wait.scrolled(60);
      expect(wait.shown, isFalse);
      wait.scrolled(0);
      expect(wait.shown, isTrue);

      var told = 0;
      wait.addListener(() => told++);
      wait.scrolled(400);
      expect(wait.shown, isTrue);
      expect(wait.onScreen, isFalse);
      expect(told, 1, reason: 'la barra lo mira para dar el aviso ella');
      warmup.markAwake();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));
      expect(wait.shown, isTrue, reason: 'arriba no se quita sin verse');
      wait.scrolled(0);
      expect(wait.shown, isFalse);
      wait.dispose();
    });

    testWidgets('a wait told on the whole screen is not told again', (
      tester,
    ) async {
      final warmup = ServerWarmup();
      final wait = HomeWait(warmup)..covered(true);
      addTearDown(wait.dispose);
      warmup.markSleeping();
      expect(wait.stage, WaitStage.none);
      expect(wait.shown, isFalse);
      // Se pidió ver lo guardado: ahora la cuenta la tarjeta.
      wait.covered(false);
      expect(wait.stage, WaitStage.asleep);
      expect(wait.shown, isTrue);

      // Tapada otra vez y el servidor contesta: no queda bostezo que enseñar.
      wait.covered(true);
      expect(wait.stage, WaitStage.none);
      warmup.markAwake();
      wait.covered(false);
      expect(wait.stage, WaitStage.none);
      await tester.pump(const Duration(seconds: 5));
      expect(wait.stage, WaitStage.none);
      expect(wait.shown, isFalse);
    });

    testWidgets('an error of its own leaves no room for the card', (
      tester,
    ) async {
      final wait = HomeWait(ServerWarmup()..markSleeping())
        ..home(loading: false, failed: false, saved: false, blocked: true);
      expect(wait.stage, WaitStage.none);
      expect(wait.onScreen, isFalse);
      wait.dispose();
    });
  });

  group('the card', () {
    late ServerWarmup warmup;
    late HomeWait wait;
    late int plays, drops, retries;

    setUpAll(() async {
      final font = FontLoader('Gabarito');
      for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
        font.addFont(rootBundle.load('assets/fonts/Gabarito-$weight.ttf'));
      }
      await font.load();
    });

    setUp(() {
      warmup = ServerWarmup();
      wait = HomeWait(warmup);
      plays = drops = retries = 0;
    });

    Future<void> render(
      WidgetTester tester, {
      String? queued,
      double width = 350,
      double scale = 1,
      Brightness brightness = Brightness.light,
      bool still = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: still,
            ),
            child: child!,
          ),
          home: _Host(
            wait: wait,
            child: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: width,
                  child: ListView(
                    children: [
                      HomeWaitCard(
                        wait: wait,
                        queued: queued,
                        onPlay: () => plays++,
                        onDropQueued: () => drops++,
                        onRetry: () => retries++,
                      ),
                      const Text('Total'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
    }

    MascotPose pose(WidgetTester tester) =>
        tester.widget<PistoMascot>(find.byType(PistoMascot)).pose;

    testWidgets('takes no room until there is something to wait for', (
      tester,
    ) async {
      await render(tester);
      expect(tester.getSize(_card).height, 0);
      expect(find.byType(PistoMascot), findsNothing);

      warmup
        ..estimate = const Duration(seconds: 25)
        ..markSleeping();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.getSize(_card).height, greaterThan(120));
      expect(find.text(WakingText.asleep), findsOneWidget);
      expect(find.text('Listo en unos 25 segundos'), findsOneWidget);
      expect(pose(tester), MascotPose.sleep);
      await tester.tap(find.text('Jugar'));
      expect(plays, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('without a measure it does not make up a number', (
      tester,
    ) async {
      warmup.markSleeping();
      await render(tester);
      expect(find.text('Puede tardar un minuto'), findsOneWidget);
      expect(tester.widget<WaitBar>(find.byType(WaitBar)).value, isNull);
    });

    testWidgets('keeps its height from one stage to the next', (tester) async {
      warmup.markSleeping();
      await render(tester);
      double height() => tester.getSize(_card).height;
      final asleep = height();
      warmup.markAwake();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(WakingText.awake), findsOneWidget);
      expect(find.text('Jugar'), findsNothing);
      expect(pose(tester), MascotPose.yawn);
      expect(height(), asleep);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('¡Listo!'), findsOneWidget);
      expect(pose(tester), MascotPose.celebrate);
      expect(height(), asleep);
      // Y se pliega entera, sin dejar hueco.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(height(), 0);
    });

    testWidgets('remembers what was asked for and lets it go', (tester) async {
      warmup.markSleeping();
      await render(tester, queued: 'te llevo a Movimientos');
      expect(find.text('Al despertar te llevo a Movimientos'), findsOneWidget);
      expect(find.text('Puede tardar un minuto'), findsNothing);
      await tester.tap(find.byTooltip('Cancelar'));
      expect(drops, 1);
    });

    testWidgets('without connection it offers to retry', (tester) async {
      warmup.markSleeping(offline: true);
      await render(tester, queued: 'abro el registro');
      expect(find.text(WakingText.offline), findsOneWidget);
      expect(
        find.text('Al volver la conexión abro el registro'),
        findsOneWidget,
      );
      expect(pose(tester), MascotPose.offline);
      expect(find.text('Jugar'), findsNothing);
      await tester.tap(find.text('Reintentar'));
      expect(retries, 1);
    });

    testWidgets('a server error is not blamed on the connection', (
      tester,
    ) async {
      warmup.markAwake();
      wait.home(loading: false, failed: true, saved: true, answered: true);
      await render(tester);
      expect(find.text(WakingText.failed), findsOneWidget);
      expect(find.text(WakingText.offline), findsNothing);
    });

    for (final (width, scale) in [(280.0, 1.0), (320.0, 1.3), (320.0, 2.0)]) {
      testWidgets('fits $width wide with text ×$scale', (tester) async {
        for (final kind in [...MascotKind.values, null]) {
          await MascotStore.instance.choose(kind);
          warmup.markSleeping(offline: kind == MascotKind.guara);
          await render(
            tester,
            width: width,
            scale: scale,
            queued: 'te llevo a Banco de la Producción',
            brightness: Brightness.dark,
          );
          expect(tester.takeException(), isNull, reason: '$kind');
        }
      });
    }

    testWidgets('with reduced motion nothing moves', (tester) async {
      warmup.markSleeping();
      await render(tester, still: true);
      expect(find.text(WakingText.asleep), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('Home', () {
    late Completer<http.Response> server;
    late int requests;

    Future<void> render(WidgetTester tester, {bool copy = false}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final original = ServerWarmup.instance;
      ServerWarmup.instance = ServerWarmup()..markAwake();
      addTearDown(() {
        ServerWarmup.instance = original;
        ResponseSnapshot.active = null;
      });
      final snapshot = ResponseSnapshot.active = ResponseSnapshot(
        MemorySnapshotStorage(),
      );
      await snapshot.bind('ana');
      if (copy) {
        snapshot.keep('/workspaces/w1/accounts?status=all', [_account(250000)]);
      }
      server = Completer<http.Response>();
      requests = 0;
      final api = ApiClient(
        baseUrl: 'https://example.test',
        auth: FakeAuth('ana'),
        snapshot: snapshot,
        transport: MockClient((request) {
          if (request.url.path.contains('accounts')) requests++;
          return server.future;
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: PrivacyScope(
            controller: PrivacyController(MemoryUsageStore()),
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
    }

    void answer(int balance) => server.complete(
      http.Response(
        jsonEncode([_account(balance)]),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );

    /// Jala desde arriba y suelta.
    Future<void> pull(WidgetTester tester) async {
      final gesture = await tester.startGesture(const Offset(180, 300));
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(0, 25));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('has no mascot of its own', (tester) async {
      await render(tester);
      answer(250000);
      await tester.pumpAndSettle();
      expect(find.textContaining('2,500.00'), findsWidgets);
      expect(find.byType(PistoMascot), findsNothing);
      expect(tester.getSize(_card).height, 0);
    });

    testWidgets('on refresh the mascot peeks by the total, then goes', (
      tester,
    ) async {
      await render(tester);
      answer(250000);
      await tester.pumpAndSettle();
      final total = tester.getTopLeft(_card).dy;

      server = Completer<http.Response>();
      await pull(tester);
      expect(requests, 2);
      final mascot = tester.widget<PistoMascot>(find.byType(PistoMascot));
      expect(mascot.pose, MascotPose.search);
      // En su rincón, sin aviso ni empujar lo de abajo, y nada baja desde arriba.
      final place = tester.getRect(find.byType(RefreshPeek));
      expect(place.right, greaterThan(390));
      expect(place.left, greaterThan(280));
      expect(find.byKey(pistoRefreshMarkKey), findsNothing);
      expect(tester.getSize(_card).height, 0);
      expect(tester.getTopLeft(_card).dy, closeTo(total, .5));

      answer(300000);
      await tester.pumpAndSettle();
      expect(find.textContaining('3,000.00'), findsWidgets);
      expect(find.byType(PistoMascot), findsNothing);
    });

    testWidgets('a refresh that fails keeps what was there and says it', (
      tester,
    ) async {
      await render(tester);
      answer(250000);
      await tester.pumpAndSettle();
      server = Completer<http.Response>();
      await pull(tester);
      server.completeError(http.ClientException('sin red'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text(WakingText.offline), findsOneWidget);
      expect(find.textContaining('2,500.00'), findsWidgets);

      // «Reintentar» busca y, al llegar, la tarjeta se despide.
      server = Completer<http.Response>();
      await tester.tap(find.text('Reintentar'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(WakingText.fetching), findsOneWidget);
      answer(300000);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('¡Listo!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(tester.getSize(_card).height, 0);
      expect(find.textContaining('3,000.00'), findsWidgets);
    });

    testWidgets('data arriving under the card never shows two of them', (
      tester,
    ) async {
      await render(tester);
      ServerWarmup.instance.markSleeping();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      // Sin copia: el esqueleto, con la tarjeta de espera arriba.
      expect(find.byType(Skeleton), findsWidgets);
      expect(find.text(WakingText.asleep), findsOneWidget);
      ServerWarmup.instance.markAwake();
      answer(250000);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        // El contenido releva al esqueleto sin fundirlo encima: la tarjeta
        // sigue en él y no puede estar dos veces.
        expect(_card, findsOneWidget);
        if (find.textContaining('2,500.00').evaluate().isNotEmpty) {
          expect(find.byType(Skeleton), findsNothing);
        }
      }
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.textContaining('2,500.00'), findsWidgets);
    });

    testWidgets('while the server sleeps the card tells it over the copy', (
      tester,
    ) async {
      await render(tester, copy: true);
      expect(find.textContaining('2,500.00'), findsWidgets);
      expect(tester.getSize(_card).height, 0);
      ServerWarmup.instance.markSleeping();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(WakingText.asleep), findsOneWidget);
      // Sin juegos que abrir no se ofrecen.
      expect(find.text('Jugar'), findsNothing);
      // Jalar con la tarjeta a la vista no trae otra mascota.
      await pull(tester);
      expect(find.byType(PistoMascot), findsOneWidget);

      ServerWarmup.instance.markAwake();
      answer(300000);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(tester.getSize(_card).height, 0);
      expect(find.textContaining('3,000.00'), findsWidgets);
    });
  });
}

Map<String, Object?> _account(int balance) => {
  'id': 'a1',
  'name': 'Ahorro',
  'currency': 'HNL',
  'balance_minor': balance,
  'include_in_total': true,
  'archived_at': null,
};
