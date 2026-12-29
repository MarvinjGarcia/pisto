import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/features/movements/movement_flow.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/api/server_warmup.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/shortcuts/app_shortcuts.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/core/widgets/waking.dart';
import 'package:money_manager/features/games/games_screen.dart';
import 'package:money_manager/features/games/puzzle_screen.dart';
import 'package:money_manager/features/home/home_wait.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'movements_test.dart' show FakeMovements;
import 'shell_tabs_test.dart' show FakeShortcuts;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth, FakeFinance;

void main() {
  group('warmup', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('a server that does not answer soon is treated as asleep', (
      tester,
    ) async {
      final answer = Completer<http.Response>();
      final warmup = ServerWarmup(transport: MockClient((_) => answer.future));
      warmup.start('https://example.test');
      await tester.pump(const Duration(milliseconds: 1000));
      expect(warmup.sleeping, isFalse, reason: 'aún dentro del margen');
      await tester.pump(const Duration(milliseconds: 600));
      expect(warmup.sleeping, isTrue);
      answer.complete(http.Response('{"status":"ok"}', 200));
      await tester.pump();
      expect(warmup.awake, isTrue);
      expect(warmup.sleeping, isFalse);
      warmup.dispose();
    });

    testWidgets('an awake server never looks asleep', (tester) async {
      final warmup = ServerWarmup(
        transport: MockClient((_) async => http.Response('{}', 200)),
      );
      var changes = 0;
      warmup.addListener(() => changes++);
      warmup.start('https://example.test');
      await tester.pump(const Duration(seconds: 3));
      expect(warmup.awake, isTrue);
      expect(warmup.sleeping, isFalse);
      expect(changes, 1);
      warmup.dispose();
    });

    testWidgets('coming back after a long while wakes it again', (
      tester,
    ) async {
      var now = DateTime(2026, 11, 29, 9);
      var answers = <Completer<http.Response>>[];
      final warmup = ServerWarmup(
        transport: MockClient((_) {
          final answer = Completer<http.Response>();
          answers.add(answer);
          return answer.future;
        }),
      )..now = () => now;
      warmup.start('https://example.test');
      await tester.pump();
      answers.single.complete(http.Response('{}', 200));
      await tester.pump();
      expect(warmup.awake, isTrue);

      // Un rato corto: el servidor sigue despierto, no se pregunta de nuevo.
      now = now.add(const Duration(minutes: 5));
      warmup.resumed();
      expect(warmup.awake, isTrue);
      expect(answers, hasLength(1));

      now = now.add(const Duration(minutes: 20));
      warmup.resumed();
      await tester.pump();
      expect(warmup.awake, isFalse);
      expect(answers, hasLength(2));
      await tester.pump(ServerWarmup.grace);
      expect(warmup.sleeping, isTrue);
      answers.last.complete(http.Response('{}', 200));
      await tester.pump();
      expect(warmup.sleeping, isFalse);
      warmup.dispose();
    });
  });

  group('without internet', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('it says so, keeps trying and tries at once when asked', (
      tester,
    ) async {
      var online = false, tries = 0;
      final warmup = ServerWarmup(
        transport: MockClient((_) async {
          tries++;
          if (!online) throw http.ClientException('sin red');
          return http.Response('{}', 200);
        }),
      )..start('https://example.test');
      await tester.pump();
      expect(tries, 1);
      expect(warmup.offline, isTrue);
      expect(warmup.sleeping, isFalse, reason: 'aún dentro del margen');
      await tester.pump(const Duration(seconds: 2));
      expect(warmup.sleeping, isTrue);
      expect(tries, 2);

      // Los intentos se espacian, pero no se acaban.
      await tester.pump(const Duration(minutes: 3));
      expect(tries, greaterThan(10));
      expect(warmup.offline, isTrue);

      final before = tries;
      warmup.knock();
      await tester.pump();
      expect(tries, before + 1);

      online = true;
      await tester.pump(const Duration(seconds: 10));
      expect(warmup.awake, isTrue);
      expect(warmup.offline, isFalse);
      expect(warmup.sleeping, isFalse);
      warmup.dispose();
    });

    testWidgets('with the app hidden it does not insist', (tester) async {
      var tries = 0;
      final warmup = ServerWarmup(
        transport: MockClient((_) async {
          tries++;
          throw http.ClientException('sin red');
        }),
      )..start('https://example.test');
      await tester.pump();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(seconds: 3));
      final before = tries;
      await tester.pump(const Duration(minutes: 5));
      expect(tries, before);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(tries, before + 1);
      warmup.dispose();
    });
  });

  test('the progress comes from what past starts took', () {
    const usual = Duration(seconds: 40);
    double at(int seconds) =>
        ServerWarmup.progressAt(Duration(seconds: seconds), usual)!;
    expect(at(0), 0);
    expect(at(20), closeTo(.45, .001));
    expect(at(40), closeTo(.9, .001));
    // Pasado lo que suele tardar casi no avanza, y nunca llega.
    expect(at(60), inExclusiveRange(.9, .97));
    expect(at(600), lessThan(.9701));
    expect(ServerWarmup.progressAt(usual, null), isNull);

    expect(
      ServerWarmup.remainingAt(const Duration(seconds: 15), usual),
      const Duration(seconds: 25),
    );
    expect(
      ServerWarmup.remainingAt(const Duration(seconds: 50), usual),
      Duration.zero,
    );
    expect(ServerWarmup.lateAt(const Duration(seconds: 69), usual), isFalse);
    expect(ServerWarmup.lateAt(const Duration(seconds: 71), usual), isTrue);
    expect(ServerWarmup.lateAt(const Duration(seconds: 89), null), isFalse);
    expect(ServerWarmup.lateAt(const Duration(seconds: 91), null), isTrue);
  });

  test('how long is left is said in round numbers', () {
    String left(int seconds) => WakingText.left(Duration(seconds: seconds));
    expect(WakingText.left(null), 'Puede tardar un minuto');
    expect(left(0), 'Ya casi…');
    expect(left(3), 'Listo en unos 5 segundos');
    expect(left(21), 'Listo en unos 25 segundos');
    expect(left(58), 'Listo en un minuto, más o menos');
    expect(left(120), 'Listo en un par de minutos');
  });

  group('app while the server sleeps', () {
    late FakeAuth auth;
    late SessionController session;
    late ThemeController theme;
    late FakeShortcuts shortcuts;
    late ServerWarmup warmup;
    final original = ServerWarmup.instance;

    Finder tab(String label) => find.descendant(
      of: find.byType(PistoNavBar),
      matching: find.byTooltip(label),
    );
    Finder inBar(String text) => find.descendant(
      of: find.byType(PistoNavBar),
      matching: find.text(text),
    );
    Finder inCard(String text) => find.descendant(
      of: find.byType(HomeWaitCard),
      matching: find.text(text),
    );

    /// [on]: la sección que se estaba viendo cuando el servidor se durmió.
    Future<void> render(
      WidgetTester tester, {
      Size size = const Size(900, 2400),
      String? on,
      bool offline = false,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      warmup = ServerWarmup.instance = ServerWarmup();
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      shortcuts = FakeShortcuts();
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
          movements: FakeMovements(),
          statistics: FakeStatistics(),
          shortcuts: shortcuts,
        ),
      );
      await tester.pumpAndSettle();
      if (on != null) {
        await tester.tap(tab(on));
        await tester.pumpAndSettle();
      }
      // Abrió con lo último guardado y el servidor no contesta.
      warmup.markSleeping(offline: offline);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    tearDown(() async {
      ServerWarmup.instance = original;
      session.dispose();
      theme.dispose();
      await auth.events.close();
    });

    /// Deja entrar el aviso (necesita un cuadro para arrancar su animación).
    /// Mientras duerme, la mascota respira: nunca se asienta.
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    /// Juegos tiene miniaturas que se mueven sin parar: sin pumpAndSettle.
    Future<void> games(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> wake(WidgetTester tester) async {
      warmup.markAwake();
      await tester.pump();
      await tester.pumpAndSettle();
    }

    testWidgets('modules and the + wait, then the last request opens', (
      tester,
    ) async {
      await render(tester);
      expect(inCard(WakingText.asleep), findsOneWidget);
      // En Inicio lo cuenta la tarjeta: la barra no lo repite.
      expect(inBar(WakingText.asleep), findsNothing);

      await tester.tap(tab('Movimientos'));
      await settle(tester);
      expect(find.byType(MovementsScreen), findsNothing);
      expect(inCard('Al despertar te llevo a Movimientos'), findsOneWidget);

      await tester.tap(tab('Registrar movimiento'));
      await settle(tester);
      expect(find.byKey(movementFlowScreenKey), findsNothing);
      expect(inCard('Al despertar abro el registro'), findsOneWidget);
      expect(find.text('Al despertar te llevo a Movimientos'), findsNothing);

      await wake(tester);
      expect(find.text(WakingText.asleep), findsNothing);
      expect(find.byKey(movementFlowScreenKey), findsOneWidget);
      expect(
        find.byType(MovementsScreen),
        findsNothing,
        reason: 'solo lo último que se pidió',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the game opens while waiting and holds the request', (
      tester,
    ) async {
      await render(tester);
      // Lo pedido antes de jugar espera a que la persona salga del juego.
      await tester.tap(tab('Movimientos'));
      await settle(tester);
      await tester.tap(inCard('Jugar'));
      await games(tester);
      expect(find.byType(GamesScreen), findsOneWidget);
      // Elige un juego; el aviso del servidor sigue arriba.
      await tester.tap(find.text('La ruta del pisto'));
      await games(tester);
      expect(find.byType(PuzzleScreen), findsOneWidget);
      expect(
        find.text('Pisto se está despertando. Te avisamos aquí.'),
        findsOneWidget,
      );

      warmup.markAwake();
      await games(tester);
      expect(find.byType(PuzzleScreen), findsOneWidget);
      expect(find.text('Pisto ya está listo.'), findsOneWidget);
      expect(find.byType(MovementsScreen), findsNothing);

      // «Volver a Pisto» sale de los juegos hasta la app.
      await tester.tap(find.text('Volver a Pisto'));
      await tester.pumpAndSettle();
      expect(find.byType(PuzzleScreen), findsNothing);
      expect(find.byType(GamesScreen), findsNothing);
      expect(find.byType(MovementsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('away from Inicio the pill tells it and opens the games', (
      tester,
    ) async {
      await render(tester, on: 'Movimientos');
      expect(inBar(WakingText.asleep), findsOneWidget);
      await tester.tap(inBar('Jugar'));
      await games(tester);
      expect(find.byType(GamesScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(inBar(WakingText.asleep), findsOneWidget);
      await wake(tester);
      expect(find.text('Jugar'), findsNothing);
      expect(inBar(WakingText.asleep), findsNothing);
      expect(find.byType(MovementsScreen), findsOneWidget);
    });

    testWidgets('the pill also tells when it takes longer than usual', (
      tester,
    ) async {
      await render(tester, on: 'Movimientos');
      expect(inBar(WakingText.asleep), findsOneWidget);
      // Ya pasó de sobra lo que suele tardar.
      warmup.estimate = const Duration(seconds: -20);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(inBar(WakingText.late), findsOneWidget);
      expect(inBar(WakingText.asleep), findsNothing);
    });

    testWidgets('Inicio opens while waiting and takes the notice along', (
      tester,
    ) async {
      await render(tester, on: 'Movimientos');
      await tester.tap(tab('Estadísticas'));
      await settle(tester);
      expect(inBar('Al despertar te llevo a Estadísticas'), findsOneWidget);
      expect(find.byType(StatisticsScreen), findsNothing);

      await tester.tap(tab('Billetera'));
      await settle(tester);
      expect(inCard('Al despertar te llevo a Estadísticas'), findsOneWidget);
      expect(inBar('Al despertar te llevo a Estadísticas'), findsNothing);
      await wake(tester);
      expect(find.byType(StatisticsScreen), findsOneWidget);
    });

    testWidgets('scrolled down, the pill takes over from the card', (
      tester,
    ) async {
      await render(tester, size: const Size(390, 640));
      expect(inBar(WakingText.asleep), findsNothing);
      final list = find
          .descendant(
            of: find.byKey(const ValueKey('one:HNL:owner:home')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(list, const Offset(0, -260));
      await settle(tester);
      expect(inBar(WakingText.asleep), findsOneWidget);
      await tester.drag(list, const Offset(0, 400));
      await settle(tester);
      expect(inBar(WakingText.asleep), findsNothing);
      expect(inCard(WakingText.asleep), findsOneWidget);
    });

    testWidgets('the request can be dropped from the card or the bar', (
      tester,
    ) async {
      await render(tester);
      const asked = 'Al despertar te llevo a Estadísticas';
      for (final drop in [
        find.byTooltip('Cancelar'),
        // Tocarla otra vez, o quedarse donde se está, también la suelta.
        tab('Estadísticas'),
        tab('Billetera'),
      ]) {
        await tester.tap(tab('Estadísticas'));
        await settle(tester);
        expect(inCard(asked), findsOneWidget);
        await tester.tap(drop);
        await settle(tester);
        expect(find.text(asked), findsNothing);
      }
      await wake(tester);
      expect(find.byType(StatisticsScreen), findsNothing);

      // Ya despierto, todo abre como siempre.
      await tester.tap(tab('Estadísticas'));
      await tester.pumpAndSettle();
      expect(find.byType(StatisticsScreen), findsOneWidget);
    });

    testWidgets('the «Registrar gasto» shortcut waits for the server', (
      tester,
    ) async {
      await render(tester);
      shortcuts.fire(AppShortcuts.addExpense);
      await settle(tester);
      expect(find.byKey(movementFlowScreenKey), findsNothing);
      expect(inCard('Al despertar abro el registro'), findsOneWidget);
      await wake(tester);
      expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    });

    testWidgets('without internet it says that instead', (tester) async {
      await render(tester, on: 'Movimientos', offline: true);
      expect(inBar(WakingText.offline), findsOneWidget);
      await tester.tap(tab('Billetera'));
      await settle(tester);
      expect(inCard(WakingText.offline), findsOneWidget);
      expect(inCard('Reintentar'), findsOneWidget);
      await wake(tester);
      expect(find.text(WakingText.offline), findsNothing);
    });
  });
}
