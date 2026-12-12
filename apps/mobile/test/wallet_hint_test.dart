import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/accounts/account_wallet.dart';
import 'package:money_manager/features/accounts/account_wallet_selector.dart';
import 'package:money_manager/features/movements/movements_screen.dart';

import 'account_wallet_test.dart' show accounts;
import 'catalog_test.dart' show CatalogFake, workspace;
import 'movements_test.dart' show FakeMovements;

/// La pista de «las cuentas se deslizan»: la tarjeta de delante se empuja a la
/// izquierda, deja asomar la siguiente y vuelve. Sale pocas veces, se corta al
/// tocar y respeta «Quitar animaciones».
void main() {
  const stack = ValueKey('movement-wallet-stack');
  const capture = ValueKey('hint-capture');
  const directory = String.fromEnvironment('WALLET_CAPTURES');

  // Solo al sacar capturas: con letra de verdad en lugar de los cuadros de Ahem.
  setUpAll(() async {
    if (directory.isEmpty) return;
    final fonts = FontLoader('Gabarito')
      ..addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await fonts.load();
    await icons.load();
  });

  double cardX(WidgetTester tester) =>
      tester.getTopLeft(find.byType(AccountWalletCard)).dx;

  Future<void> shoot(WidgetTester tester, String name) async {
    if (directory.isEmpty) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(capture),
      );
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File('$directory/hint-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  group('selector', () {
    String? selected;
    var played = 0;

    Future<void> pump(
      WidgetTester tester, {
      bool hint = true,
      bool reduce = false,
    }) async {
      selected = null;
      played = 0;
      tester.view.physicalSize = const Size(390, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: capture,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: pistoTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: child!,
            ),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: StatefulBuilder(
                  builder: (context, setState) => AccountWalletSelector(
                    accounts: accounts(),
                    selected: selected,
                    onSelected: (id) => setState(() => selected = id),
                    hint: hint,
                    onHintPlayed: () => played++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('pushes the front card left and brings it back', (
      tester,
    ) async {
      await pump(tester);
      final rest = cardX(tester);
      await shoot(tester, '0-rest');

      // Primero se asienta la pantalla: nada se mueve ni se cuenta todavía.
      await tester.pump(const Duration(milliseconds: 800));
      expect(cardX(tester), rest);
      expect(played, 0);

      // Salta el temporizador y arranca el empujón en el cuadro siguiente.
      await tester.pump(const Duration(milliseconds: 100));
      expect(played, 1);
      await tester.pump(const Duration(milliseconds: 190));
      await shoot(tester, '1-going');
      await tester.pump(const Duration(milliseconds: 190));
      expect(cardX(tester), lessThan(rest - 25));
      await shoot(tester, '2-peak');

      // Se detiene un instante y vuelve (cada tramo arranca un cuadro después).
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      await shoot(tester, '3-back');
      await tester.pumpAndSettle();
      expect(cardX(tester), closeTo(rest, .01));
      await shoot(tester, '4-rest');
      expect(played, 1);
      expect(selected, isNull, reason: 'una pista no cambia de cuenta');
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows once per screen, not again on rebuilds', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      expect(played, 1);
    });

    testWidgets('stays still when no hint is asked for', (tester) async {
      await pump(tester, hint: false);
      final rest = cardX(tester);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(cardX(tester), rest);
      }
      expect(played, 0);
    });

    testWidgets('stays still with reduced animations', (tester) async {
      await pump(tester, reduce: true);
      final rest = cardX(tester);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(cardX(tester), rest);
      }
      expect(played, 0);
    });

    testWidgets('a swipe takes over: the card goes back and it never repeats', (
      tester,
    ) async {
      await pump(tester);
      final rest = cardX(tester);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(cardX(tester), lessThan(rest - 25));

      await tester.drag(find.byKey(stack), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(selected, isNotNull, reason: 'el deslizamiento sí cambia');
      expect(cardX(tester), closeTo(rest, .01));

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(cardX(tester), closeTo(rest, .01));
      expect(played, 1);
    });

    testWidgets('touching before it starts cancels it', (tester) async {
      await pump(tester);
      final rest = cardX(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.drag(find.byKey(stack), const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(played, 0);
      expect(cardX(tester), closeTo(rest, .01));
    });

    testWidgets('leaving the screen mid-hint leaves nothing running', (
      tester,
    ) async {
      await pump(tester);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  });

  group('Movimientos', () {
    late UsageStore store;

    Future<double> lowestCard(WidgetTester tester) async {
      var lowest = double.infinity;
      var rest = double.nan;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byType(AccountWalletCard).evaluate().isEmpty) continue;
        final x = cardX(tester);
        if (rest.isNaN) rest = x;
        lowest = math.min(lowest, x);
        rest = math.max(rest, x);
      }
      return rest - lowest;
    }

    Future<void> open(WidgetTester tester, {UsageStore? usage}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(
            body: MovementsScreen(
              workspace: workspace,
              finance: CatalogFake()..accountRows.addAll(accounts()),
              repository: FakeMovements(),
              showCreateButton: false,
              usage: usage,
            ),
          ),
        ),
      );
    }

    setUp(() => store = MemoryUsageStore());

    testWidgets('the first visits show the hint and count it', (tester) async {
      await open(tester, usage: store);
      expect(await lowestCard(tester), greaterThan(25));
      expect(await store.walletHints(), 1);
    });

    testWidgets('after three showings it stops', (tester) async {
      await store.saveWalletHints(3);
      await open(tester, usage: store);
      expect(await lowestCard(tester), 0);
      expect(await store.walletHints(), 3);
    });

    testWidgets('without preferences there is no hint', (tester) async {
      await open(tester);
      expect(await lowestCard(tester), 0);
    });

    testWidgets('changing account once is enough: it is not shown again', (
      tester,
    ) async {
      await open(tester, usage: store);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.drag(find.byKey(stack), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(await store.walletHints(), 3);
      // Ya en la segunda tarjeta de la pila.
      expect(find.bySemanticsLabel(RegExp(r'Tarjeta 2 de')), findsOneWidget);
    });
  });
}
