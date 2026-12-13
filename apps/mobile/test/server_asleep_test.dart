import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/api/server_warmup.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/shortcuts/app_shortcuts.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/games/games_screen.dart';
import 'package:money_manager/features/games/puzzle_screen.dart';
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

  group('app while the server sleeps', () {
    late FakeAuth auth;
    late SessionController session;
    late ThemeController theme;
    late FakeShortcuts shortcuts;
    late ServerWarmup warmup;
    final original = ServerWarmup.instance;

    Future<void> render(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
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
      // Abrió con lo último guardado y el servidor no contesta.
      warmup.markSleeping();
      await tester.pump(const Duration(milliseconds: 300));
    }

    tearDown(() async {
      ServerWarmup.instance = original;
      session.dispose();
      theme.dispose();
      await auth.events.close();
    });

    Finder tab(String label) => find.descendant(
      of: find.byType(PistoNavBar),
      matching: find.byTooltip(label),
    );

    /// Deja entrar el aviso (necesita un cuadro para arrancar su animación).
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
      expect(find.text('Despertando el servidor…'), findsOneWidget);

      await tester.tap(tab('Movimientos'));
      await settle(tester);
      expect(find.byType(MovementsScreen), findsNothing);
      // El aviso ya lo dice: la píldora no se le encima.
      expect(find.text('Despertando el servidor…'), findsNothing);
      expect(
        find.text(
          'El servidor está despertando. Te llevamos a Movimientos en cuanto '
          'responda.',
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.byTooltip('Registrar movimiento (esperando al servidor)'),
      );
      await settle(tester);
      expect(find.text('Nuevo movimiento'), findsNothing);
      expect(
        find.text(
          'El servidor está despertando. Abrimos el registro en cuanto '
          'responda.',
        ),
        findsOneWidget,
      );

      await wake(tester);
      expect(find.text('Despertando el servidor…'), findsNothing);
      expect(find.textContaining('El servidor está despertando'), findsNothing);
      expect(find.text('Nuevo movimiento'), findsOneWidget);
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
      expect(find.text('Jugar'), findsOneWidget);
      // Lo pedido antes de jugar espera a que la persona salga del juego.
      await tester.tap(tab('Movimientos'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Jugar'));
      await games(tester);
      expect(find.byType(GamesScreen), findsOneWidget);
      // Elige un juego; el aviso del servidor sigue arriba.
      await tester.tap(find.text('La ruta del pisto'));
      await games(tester);
      expect(find.byType(PuzzleScreen), findsOneWidget);
      expect(
        find.text('Despertando el servidor… Te avisamos aquí.'),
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

    testWidgets('the waiting pill opens the game', (tester) async {
      await render(tester);
      await tester.tap(find.text('Jugar'));
      await games(tester);
      expect(find.byType(GamesScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      // La píldora de espera anima su cargador: no se asienta.
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Despertando el servidor…'), findsOneWidget);
      await wake(tester);
      expect(find.text('Jugar'), findsNothing);
    });

    testWidgets('cancel drops the request', (tester) async {
      await render(tester);
      await tester.tap(tab('Estadísticas'));
      await settle(tester);
      await tester.tap(find.text('Cancelar'));
      await settle(tester);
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
      expect(find.text('Nuevo movimiento'), findsNothing);
      await wake(tester);
      expect(find.text('Nuevo movimiento'), findsOneWidget);
    });
  });
}
