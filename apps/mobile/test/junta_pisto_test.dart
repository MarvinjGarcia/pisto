import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/server_warmup.dart';
import 'package:money_manager/core/brand/junta_pisto.dart';
import 'package:money_manager/core/brand/pisto_loading.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/widgets/waking.dart';
import 'package:money_manager/features/games/games_screen.dart';
import 'package:money_manager/features/games/games_store.dart';
import 'package:money_manager/features/games/puzzle_sessions.dart';
import 'package:money_manager/features/junta_pisto/junta_pisto_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/workspace_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

const _field = Size(360, 400);

/// Corre el juego [seconds] segundos en pasos de un cuadro.
void _run(JuntaPistoModel model, double seconds, {Size size = _field}) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    model.step(1 / 60, size);
  }
}

/// Algo que cae justo sobre la alcancía.
JuntaItem _overBasket(JuntaPistoModel model, JuntaItemKind kind) {
  final item = JuntaItem(
    kind,
    x: model.basketCenter(_field.width) / _field.width,
    speed: 300,
    y: JuntaPistoModel.mouthY(_field.height) - 4,
  );
  model.items.add(item);
  return item;
}

class _PendingWorkspaces extends FakeFinance {
  final result = Completer<List<Workspace>>();
  @override
  Future<List<Workspace>> workspaces() => result.future;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    JuntaPistoModel.resetStored();
    JuntaPistoModel.resetSession();
  });

  group('rules', () {
    test('only coins fall while one learns, then bills and receipts', () {
      final model = JuntaPistoModel(random: math.Random(7))..closing = false;
      final kinds = <JuntaItemKind>{};
      for (var t = 0.0; t < 5.5; t += 1 / 60) {
        model.step(1 / 60, _field);
        kinds.addAll(model.items.map((item) => item.kind));
      }
      expect(kinds, {JuntaItemKind.coin});
      for (var t = 0.0; t < 40; t += 1 / 60) {
        model.step(1 / 60, _field);
        kinds.addAll(model.items.map((item) => item.kind));
      }
      expect(kinds, containsAll(JuntaItemKind.values));
      expect(model.sawReceipt, isTrue);
    });

    test('the basket follows the finger and catches what falls in', () {
      final model = JuntaPistoModel(random: math.Random(1))..steer(.9);
      _run(model, .5);
      expect(model.basket, closeTo(.9, .01));
      model.items.clear();
      _overBasket(model, JuntaItemKind.coin);
      final caught = model.step(1 / 30, _field);
      expect(caught.single.kind, JuntaItemKind.coin);
      expect(model.score, JuntaPistoModel.coinValue);
      expect(model.pops.single.amount, JuntaPistoModel.coinValue);
    });

    test('what falls far from the basket is missed, without penalty', () {
      final model = JuntaPistoModel(random: math.Random(1))..closing = true;
      model.items.add(
        JuntaItem(JuntaItemKind.coin, x: .02, speed: 300, y: 300),
      );
      model.steer(1);
      _run(model, 1);
      expect(model.items, isEmpty);
      expect(model.score, 0);
    });

    test('receipts subtract and break the streak, never below zero', () {
      final model = JuntaPistoModel(random: math.Random(1))..closing = true;
      _overBasket(model, JuntaItemKind.receipt);
      model.step(1 / 30, _field);
      expect(model.score, 0);
      _overBasket(model, JuntaItemKind.bill);
      model.step(1 / 30, _field);
      _overBasket(model, JuntaItemKind.receipt);
      model.step(1 / 30, _field);
      expect(
        model.score,
        JuntaPistoModel.billValue + JuntaPistoModel.receiptValue,
      );
      expect(model.streak, 0);
    });

    test('a streak makes every coin worth double', () {
      final model = JuntaPistoModel(random: math.Random(1))..closing = true;
      for (var i = 0; i < JuntaPistoModel.streakForDouble; i++) {
        _overBasket(model, JuntaItemKind.coin);
        model.step(1 / 30, _field);
      }
      expect(model.doubled, isTrue);
      expect(model.pops.any((pop) => pop.label == 'Racha ×2'), isTrue);
      final before = model.score;
      _overBasket(model, JuntaItemKind.coin);
      model.step(1 / 30, _field);
      expect(model.score - before, JuntaPistoModel.coinValue * 2);
    });

    test('once the server answers nothing new falls', () {
      final model = JuntaPistoModel(random: math.Random(3));
      _run(model, 3);
      expect(model.items, isNotEmpty);
      model.closing = true;
      _run(model, 4);
      expect(model.items, isEmpty);
    });
  });

  group('result', () {
    test('nothing to say if nobody played', () {
      JuntaPistoModel.session.started = true;
      expect(JuntaPistoModel.takeResult(), isNull);
    });

    test('says the amount, keeps the record and starts over', () async {
      await JuntaPistoModel.load();
      final first = JuntaPistoModel.session
        ..started = true
        ..caught = 3
        ..score = 1200;
      final result = JuntaPistoModel.takeResult()!;
      expect(
        JuntaPistoModel.describe(result),
        'Juntaste L 12.00 mientras Pisto despertaba.',
      );
      expect(identical(JuntaPistoModel.session, first), isFalse);
      expect(JuntaPistoModel.takeResult(), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(
        (await SharedPreferences.getInstance()).getInt(
          'pisto.juntaPisto.record',
        ),
        1200,
      );

      JuntaPistoModel.session
        ..started = true
        ..caught = 1
        ..score = 500;
      expect(
        JuntaPistoModel.describe(JuntaPistoModel.takeResult()!),
        'Juntaste L 5.00 mientras Pisto despertaba. Tu récord: L 12.00.',
      );

      await JuntaPistoModel.rememberCurrency('USD');
      JuntaPistoModel.session
        ..started = true
        ..caught = 9
        ..score = 2500;
      expect(
        JuntaPistoModel.describe(JuntaPistoModel.takeResult()!),
        r'¡Nuevo récord! Juntaste $25.00 mientras Pisto despertaba.',
      );
      expect(JuntaPistoModel.record, 2500);
    });

    test('the record and currency come back on the next opening', () async {
      SharedPreferences.setMockInitialValues({
        'pisto.juntaPisto.record': 800,
        'pisto.juntaPisto.currency': 'EUR',
      });
      await JuntaPistoModel.load();
      expect(JuntaPistoModel.record, 800);
      expect(JuntaPistoModel.currency, 'EUR');
    });
  });

  group('waiting screen', () {
    Future<void> pump(
      WidgetTester tester,
      ServerWarmup warmup, {
      bool reduce = false,
    }) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: child!,
          ),
          home: Scaffold(body: PistoLoadingView(slow: true, warmup: warmup)),
        ),
      );
    }

    Future<void> play(WidgetTester tester) async {
      await tester.tap(find.text('Jugar mientras'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('a long wait offers the game; dragging collects coins', (
      tester,
    ) async {
      PistoBrandIntro.resetEntry();
      final warmup = ServerWarmup();
      await pump(tester, warmup);
      await tester.pump(const Duration(milliseconds: 600));
      // El juego se ofrece; no se pone solo.
      expect(find.byType(JuntaPistoGame), findsNothing);
      await play(tester);
      expect(find.byType(JuntaPistoGame), findsOneWidget);
      expect(find.text(WakingText.asleep), findsOneWidget);
      expect(find.text('Desliza para mover la alcancía'), findsOneWidget);
      expect(find.text('L 0.00'), findsOneWidget);

      // Seguir cada moneda con el dedo durante unos segundos.
      final game = tester.getRect(
        find
            .descendant(
              of: find.byType(JuntaPistoGame),
              matching: find.byType(CustomPaint),
            )
            .last,
      );
      final model = JuntaPistoModel.session;
      final gesture = await tester.startGesture(game.center);
      for (var frame = 0; frame < 300; frame++) {
        final next = model.items.isEmpty
            ? null
            : model.items.reduce((a, b) => a.y > b.y ? a : b);
        if (next != null && next.kind != JuntaItemKind.receipt) {
          await gesture.moveTo(
            Offset(game.left + next.x * game.width, game.center.dy),
          );
        }
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      expect(model.steered, isTrue);
      expect(model.caught, greaterThan(0));
      expect(find.text('Desliza para mover la alcancía'), findsNothing);
      expect(tester.takeException(), isNull);

      // El servidor contesta: deja de caer lo nuevo y lo dice.
      warmup.markAwake();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(WakingText.awake), findsOneWidget);
      expect(find.text('¡Pisto despertó! Ya entramos…'), findsOneWidget);
      expect(model.closing, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('no game with reduced motion or in a short wait', (
      tester,
    ) async {
      await pump(tester, ServerWarmup(), reduce: true);
      await tester.pumpAndSettle();
      expect(find.text(WakingText.asleep), findsOneWidget);
      expect(find.text('Jugar mientras'), findsNothing);
      expect(find.byType(JuntaPistoGame), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(body: PistoLoadingView(warmup: ServerWarmup())),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Preparando tu espacio…'), findsOneWidget);
      expect(find.byType(JuntaPistoGame), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the game keeps going across waiting screens', (tester) async {
      final warmup = ServerWarmup();
      await pump(tester, warmup);
      await play(tester);
      for (var frame = 0; frame < 120; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final model = JuntaPistoModel.session;
      final played = model.time;
      expect(played, greaterThan(1));
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(
            body: PistoLoadingView(
              key: const ValueKey(2),
              slow: true,
              warmup: warmup,
            ),
          ),
        ),
      );
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(identical(JuntaPistoModel.session, model), isTrue);
      expect(model.time, greaterThan(played));
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('entering the app says what was collected', (tester) async {
    final finance = _PendingWorkspaces();
    final auth = FakeAuth('user');
    final theme = ThemeController(persist: false);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspaceShell(repository: finance, auth: auth, theme: theme),
      ),
    );
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Jugar mientras'));
    await tester.pump();
    expect(find.byType(JuntaPistoGame), findsOneWidget);
    // Como si se hubiera jugado.
    JuntaPistoModel.session
      ..caught = 4
      ..score = 700;
    finance.result.complete(const [
      Workspace(id: 'one', name: 'Personal', currency: 'USD', role: 'owner'),
    ]);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(JuntaPistoGame), findsNothing);
    // En la moneda del espacio que se abrió.
    expect(
      find.text(r'Juntaste $7.00 mientras Pisto despertaba.'),
      findsOneWidget,
    );
    expect(JuntaPistoModel.currency, 'USD');
    await tester.pumpWidget(const SizedBox());
    theme.dispose();
    await auth.events.close();
    await auth.recoveryEvents.close();
  });

  group('from «Más»', () {
    Future<void> open(WidgetTester tester, {bool reduce = false}) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: child!,
          ),
          home: Scaffold(
            body: JuntaPistoScreen(
              round: const Duration(seconds: 3),
              random: math.Random(2),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets(
      'explains the rules, plays a timed round and keeps the record',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'pisto.juntaPisto.record': 100,
        });
        await open(tester);
        expect(find.text('Junta pisto'), findsOneWidget);
        expect(find.text('+L 1.00'), findsOneWidget);
        expect(find.text('Tu récord: L 1.00'), findsOneWidget);
        await tester.tap(find.text('Jugar'));
        await tester.pump();
        expect(find.byType(JuntaPistoGame), findsOneWidget);

        // Seguir lo que cae hasta que se acabe el tiempo.
        final game = tester.getRect(find.byType(JuntaPistoGame));
        final gesture = await tester.startGesture(game.center);
        for (var frame = 0; frame < 60 * 12; frame++) {
          if (find.byType(JuntaPistoGame).evaluate().isEmpty) break;
          await tester.pump(const Duration(milliseconds: 16));
          final state = find.byType(JuntaPistoGame).evaluate();
          if (state.isEmpty) break;
          final model = (state.single.widget as JuntaPistoGame).model!;
          final coins = model.items.where(
            (i) => i.kind != JuntaItemKind.receipt,
          );
          if (coins.isNotEmpty) {
            final next = coins.reduce((a, b) => a.y > b.y ? a : b);
            await gesture.moveTo(
              Offset(game.left + next.x * game.width, game.center.dy),
            );
          }
        }
        await gesture.up();
        for (var frame = 0; frame < 30; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(find.byType(JuntaPistoGame), findsNothing);
        expect(find.text('¡Tiempo!'), findsOneWidget);
        expect(find.text('¡Nuevo récord!'), findsOneWidget);
        expect(find.text('Antes era L 1.00.'), findsOneWidget);
        expect(JuntaPistoModel.record, greaterThan(100));

        await tester.tap(find.text('Jugar otra vez'));
        await tester.pump();
        expect(find.byType(JuntaPistoGame), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('leaving in the middle of a round keeps the record', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      GamesStore.instance.reset();
      PuzzleSessions.instance.reset();
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: const Scaffold(body: GamesScreen()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Junta pisto'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Jugar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final game = find.byType(JuntaPistoGame);
      // Se oye como un juego, no como una espera.
      expect(
        find.bySemanticsLabel(RegExp('^Mueve la alcancía para juntar monedas')),
        findsOneWidget,
      );
      tester.widget<JuntaPistoGame>(game).model!.score = 1200;
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(JuntaPistoModel.record, 1200);
      expect(find.text('Récord: L 12.00'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('pisto.juntaPisto.record'), 1200);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('in Navidad the rules show the ornament that really falls', (
      tester,
    ) async {
      final key = GlobalKey();
      Future<Color> center(String? season) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: pistoTheme(Brightness.light, season: season),
            home: Center(
              child: RepaintBoundary(
                key: key,
                child: const JuntaItemMark(JuntaItemKind.coin),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return (await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = (await image.toByteData())!;
          final at = (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
          return Color.fromARGB(
            bytes.getUint8(at + 3),
            bytes.getUint8(at),
            bytes.getUint8(at + 1),
            bytes.getUint8(at + 2),
          );
        }))!;
      }

      final ornament = await center('navidad');
      expect(ornament.r, greaterThan(ornament.g * 2));
      final coin = await center(null);
      expect(coin.r, lessThan(.4));

      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light, season: 'navidad'),
          home: const Scaffold(body: JuntaPistoScreen()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Esfera de Navidad'), findsOneWidget);
      expect(find.text('Moneda'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('with reduced motion it says why it cannot be played', (
      tester,
    ) async {
      await open(tester, reduce: true);
      expect(find.text('Jugar'), findsNothing);
      expect(find.textContaining('necesita animaciones'), findsOneWidget);
    });

    testWidgets('«Más» → Juegos has it', (tester) async {
      final auth = FakeAuth('user');
      final theme = ThemeController(persist: false);
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceShell(
            repository: FakeFinance(),
            auth: auth,
            theme: theme,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Más'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Juegos'));
      // Las miniaturas de Juegos se mueven sin parar: sin pumpAndSettle.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Junta pisto'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Jugar'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      theme.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    });
  });
}
