import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/brand/boot_curtain.dart';
import 'package:money_manager/core/brand/pisto_loading.dart';
import 'package:money_manager/core/motion/flight.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/auth/login_screen.dart';
import 'package:money_manager/features/workspaces/workspace_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

void main() {
  group('waiting screen', () {
    double statusOpacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byType(AfterIntro),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;
    Widget screen({bool still = false}) => MaterialApp(
      theme: pistoTheme(Brightness.light),
      builder: (context, home) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: home!,
      ),
      home: const Scaffold(body: PistoLoadingView()),
    );

    testWidgets('the status line waits until the logo has landed', (
      tester,
    ) async {
      PistoBrandIntro.resetEntry();
      addTearDown(PistoBrandIntro.resetEntry);
      await tester.pumpWidget(screen());
      expect(find.text('Preparando tu espacio…'), findsOneWidget);
      // Mientras el círculo de la entrada pasa por encima, no se ve.
      expect(statusOpacity(tester), 0);
      await tester.pump(PistoBrandIntro.entryDuration * .3);
      expect(statusOpacity(tester), 0);
      await tester.pump(PistoBrandIntro.entryDuration * .2);
      expect(statusOpacity(tester), inExclusiveRange(0, 1));
      await tester.pump(PistoBrandIntro.entryDuration);
      expect(statusOpacity(tester), 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('with reduced motion it is there from the start', (
      tester,
    ) async {
      PistoBrandIntro.resetEntry();
      addTearDown(PistoBrandIntro.resetEntry);
      await tester.pumpWidget(screen(still: true));
      expect(statusOpacity(tester), 1);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('the waiting cards on the way out', () {
    late AnimationController exit;
    const wallet = Rect.fromLTWH(30, 90, 320, 200);
    Widget screen({required bool withWallet}) => MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            if (withWallet)
              Positioned.fromRect(
                rect: wallet,
                child: const FlightAnchor(
                  id: PeekingCards.walletAnchor,
                  child: SizedBox.expand(),
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: PeekingCards(exit: exit),
            ),
          ],
        ),
      ),
    );
    // Las tarjetas, tal como se ven (con lo que se hayan movido o encogido).
    Finder cards() => find
        .descendant(
          of: find.byType(PeekingCards),
          matching: find.byType(SizedBox),
        )
        .first;
    double opacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find.ancestor(of: cards(), matching: find.byType(Opacity)).first,
        )
        .opacity;

    setUp(() {
      PeekingCards.reset();
      exit = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 1),
      );
    });
    tearDown(() {
      exit.dispose();
      PeekingCards.reset();
    });

    testWidgets('fly to the wallet, shrink to its width and blend into it', (
      tester,
    ) async {
      await tester.pumpWidget(screen(withWallet: true));
      await tester.pumpAndSettle();
      final rest = tester.getRect(cards());
      expect(rest.width, isNot(wallet.width));
      exit.value = .4;
      await tester.pump();
      final midway = tester.getRect(cards());
      expect(midway.top, inExclusiveRange(wallet.top, rest.top));
      expect(opacity(tester), 1, reason: 'viajan enteras');
      exit.value = .8;
      await tester.pump();
      final landed = tester.getRect(cards());
      expect(landed.topCenter.dx, closeTo(wallet.topCenter.dx, .01));
      expect(landed.top, closeTo(wallet.top, .01));
      expect(landed.width, closeTo(wallet.width, .01));
      expect(opacity(tester), inExclusiveRange(0, 1));
      exit.value = 1;
      await tester.pump();
      expect(opacity(tester), 0);
    });

    testWidgets('with no wallet to go to they rise and fade as before', (
      tester,
    ) async {
      await tester.pumpWidget(screen(withWallet: false));
      await tester.pumpAndSettle();
      final rest = tester.getRect(cards());
      exit.value = .8;
      await tester.pump();
      final gone = tester.getRect(cards());
      expect(gone.top, closeTo(rest.top - 260, .01));
      expect(gone.width, rest.width);
      expect(opacity(tester), 0);
    });
  });

  testWidgets('the season greeting waits until the curtain is gone', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    BootCurtain.enabled = true;
    BootCurtain.reset();
    PistoBrandIntro.resetEntry();
    addTearDown(() {
      BootCurtain.enabled = false;
      BootCurtain.reset();
      PistoBrandIntro.resetEntry();
    });
    DateTime christmas() => DateTime(2026, 12, 20, 10);
    final auth = FakeAuth('user');
    final session = SessionController(auth);
    final theme = ThemeController(persist: false, clock: christmas);
    addTearDown(() async {
      session.dispose();
      theme.dispose();
      await auth.events.close();
    });
    await tester.pumpWidget(
      MoneyManagerApp(
        session: session,
        repository: FakeFinance(),
        theme: theme,
        clock: christmas,
      ),
    );
    final greeting = find.textContaining('¡Llegó');
    // Toda la entrada y toda la salida de la cortina, cuadro a cuadro: mientras
    // quede algo de ella, el saludo no asoma (taparía la billetera que llega).
    var curtains = 0;
    for (var i = 0; i < 200 && greeting.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byType(BootCurtain).evaluate().isNotEmpty) {
        curtains++;
        expect(greeting, findsNothing, reason: 'a los ${i * 20} ms');
      }
    }
    expect(curtains, greaterThan(20), reason: 'la cortina se vio');
    expect(greeting, findsOneWidget);
    expect(find.byType(BootCurtain), findsNothing);
    expect(BootCurtain.showing.value, isFalse);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  group('signing in', () {
    late FakeAuth auth;
    late SessionController session;
    late ThemeController theme;

    Future<void> render(WidgetTester tester) async {
      auth = FakeAuth();
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      addTearDown(() async {
        session.dispose();
        theme.dispose();
        await auth.events.close();
      });
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> signIn(WidgetTester tester) async {
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'test@example.invalid',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
      await tester.tap(find.text('Ingresar'));
      await tester.pump();
    }

    double formOpacity(WidgetTester tester) => tester
        .widget<FadeTransition>(
          find
              .descendant(
                of: find.byType(LoginScreen),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    void useCurtain() {
      BootCurtain.enabled = true;
      BootCurtain.reset();
      PistoBrandIntro.resetEntry();
      addTearDown(() {
        BootCurtain.enabled = false;
        BootCurtain.reset();
        PistoBrandIntro.resetEntry();
      });
    }

    testWidgets('the form fades out, then the app opens with its entrance', (
      tester,
    ) async {
      useCurtain();
      await render(tester);
      expect(formOpacity(tester), 1);
      // Como si la entrada ya se hubiera visto en esta apertura.
      PistoBrandIntro.progress.value = 1;
      await signIn(tester);
      // Ya hay sesión, pero la app no corta: primero se va el formulario.
      expect(auth.userId, 'user');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(WorkspaceShell), findsNothing);
      await tester.pump(LoginScreen.leaveDuration ~/ 2);
      expect(formOpacity(tester), inExclusiveRange(0, 1));
      expect(find.text('Ingresar').hitTestable(), findsNothing);
      await tester.pump(LoginScreen.leaveDuration);
      await tester.pump();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(WorkspaceShell), findsOneWidget);
      // La entrada de la marca empieza de cero, como al abrir la app.
      expect(PistoBrandIntro.progress.value, lessThan(.3));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(PistoBrandIntro.entryDuration);
      await tester.pump();
      expect(find.byType(BootCurtain), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(BootCurtain), findsNothing);
      expect(find.text('Tienes en total'), findsOneWidget);
    });

    testWidgets('a second sign-in in the same run gets the entrance again', (
      tester,
    ) async {
      useCurtain();
      await render(tester);
      await signIn(tester);
      await tester.pumpAndSettle();
      expect(find.text('Tienes en total'), findsOneWidget);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(formOpacity(tester), 1);

      await signIn(tester);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(LoginScreen.leaveDuration);
      await tester.pump();
      expect(find.byType(WorkspaceShell), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(PistoBrandIntro.entryDuration);
      await tester.pump();
      expect(find.byType(BootCurtain), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Tienes en total'), findsOneWidget);
    });

    testWidgets('losing the session while leaving brings the form back whole', (
      tester,
    ) async {
      await render(tester);
      await signIn(tester);
      await tester.pump(LoginScreen.leaveDuration ~/ 2);
      expect(formOpacity(tester), lessThan(1));
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(WorkspaceShell), findsNothing);
      expect(formOpacity(tester), 1);
      expect(find.text('Ingresar').hitTestable(), findsOneWidget);
      // Y se puede volver a entrar.
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();
      expect(find.text('Tienes en total'), findsOneWidget);
    });

    testWidgets('covered by another screen it leaves without waiting', (
      tester,
    ) async {
      final auth = FakeAuth();
      addTearDown(auth.events.close);
      var left = 0;
      // Tapada, la pantalla no tiene reloj: un fundido no terminaría nunca.
      Widget screen({required bool leaving}) => MaterialApp(
        home: TickerMode(
          enabled: false,
          child: LoginScreen(
            auth: auth,
            leaving: leaving,
            onLeft: () => left++,
          ),
        ),
      );
      await tester.pumpWidget(screen(leaving: false));
      await tester.pump();
      expect(left, 0);
      await tester.pumpWidget(screen(leaving: true));
      await tester.pump();
      expect(left, 1);
    });

    testWidgets('with reduced motion the app opens at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await render(tester);
      await signIn(tester);
      await tester.pump();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(WorkspaceShell), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Tienes en total'), findsOneWidget);
    });
  });
}
