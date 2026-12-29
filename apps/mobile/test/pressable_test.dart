import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/motion/page_transitions.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pressable.dart';

Widget host(Widget child, {bool still = false}) => MaterialApp(
  theme: pistoTheme(Brightness.light),
  builder: (context, home) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    child: home!,
  ),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  setUp(PressOrigin.forget);
  tearDown(PressOrigin.forget);

  group('Sinks', () {
    const box = ValueKey('caja');
    Widget card({bool still = false, bool enabled = true, VoidCallback? tap}) =>
        host(
          Sinks(
            enabled: enabled,
            child: GestureDetector(
              onTap: tap ?? () {},
              child: const SizedBox(
                key: box,
                width: 200,
                height: 80,
                child: Text('Fila'),
              ),
            ),
          ),
          still: still,
        );
    // Lo que se ve en pantalla, no lo que dice el widget.
    double width(WidgetTester tester) => tester.getRect(find.byKey(box)).width;
    const sunk = 200 * .94;
    Future<TestGesture> press(WidgetTester tester) async {
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Fila')),
      );
      // El reloj arranca en este cuadro.
      await tester.pump();
      return finger;
    }

    testWidgets('sinks while pressed and bounces back on release', (
      tester,
    ) async {
      await tester.pumpWidget(card());
      expect(width(tester), 200);
      final finger = await press(tester);
      await tester.pump(Sinks.sinkDuration ~/ 2);
      expect(width(tester), inExclusiveRange(sunk, 200));
      await tester.pump(Sinks.sinkDuration);
      expect(width(tester), closeTo(sunk, .001));
      // Mientras se aprieta, ahí se queda.
      await tester.pump(const Duration(seconds: 1));
      expect(width(tester), closeTo(sunk, .001));
      await finger.up();
      await tester.pump();
      // Vuelve pasándose un poco de su tamaño (el rebote) y se asienta.
      var widest = 0.0;
      for (var ms = 0; ms < Sinks.riseDuration.inMilliseconds; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        widest = math.max(widest, width(tester));
      }
      expect(widest, inExclusiveRange(201, 203), reason: 'rebota a la vista');
      await tester.pumpAndSettle();
      expect(width(tester), 200);
    });

    testWidgets('a quick tap still shows: it finishes sinking, then lets go', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(card(tap: () => taps++));
      final finger = await press(tester);
      await tester.pump(const Duration(milliseconds: 30));
      final early = width(tester);
      await finger.up();
      expect(taps, 1);
      // Ya se soltó, pero sigue hundiéndose hasta el fondo…
      await tester.pump(const Duration(milliseconds: 40));
      expect(width(tester), lessThan(early));
      await tester.pump(Sinks.sinkDuration);
      expect(width(tester), closeTo(sunk, .001));
      // …y solo entonces vuelve.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(width(tester), greaterThan(sunk + 1));
      await tester.pumpAndSettle();
      expect(width(tester), 200);
    });

    testWidgets('lets go when the finger drags away, as when scrolling', (
      tester,
    ) async {
      await tester.pumpWidget(card());
      final finger = await press(tester);
      await tester.pump(Sinks.sinkDuration * 2);
      // Un temblor del dedo no la suelta.
      await finger.moveBy(const Offset(0, 6));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(width(tester), closeTo(sunk, .001));
      await finger.moveBy(const Offset(0, 30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(width(tester), greaterThan(sunk + 1));
      await finger.up();
      await tester.pumpAndSettle();
      expect(width(tester), 200);
    });

    testWidgets('a cancelled touch lets go too', (tester) async {
      await tester.pumpWidget(card());
      final finger = await press(tester);
      await tester.pump(Sinks.sinkDuration * 2);
      expect(width(tester), closeTo(sunk, .001));
      await finger.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(width(tester), greaterThan(sunk + 1));
      await tester.pumpAndSettle();
      expect(width(tester), 200);
    });

    testWidgets('does not take the tap from the button inside', (tester) async {
      var taps = 0;
      await tester.pumpWidget(card(tap: () => taps++));
      await tester.tap(find.text('Fila'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('stays put when disabled', (tester) async {
      await tester.pumpWidget(card(enabled: false));
      final finger = await press(tester);
      await tester.pump(Sinks.sinkDuration * 2);
      expect(width(tester), 200);
      await finger.up();
      await tester.pumpAndSettle();
    });

    testWidgets('changes at once with reduced motion', (tester) async {
      await tester.pumpWidget(card(still: true));
      final finger = await press(tester);
      expect(width(tester), closeTo(sunk, .001));
      await finger.up();
      await tester.pump();
      expect(width(tester), 200);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('Pressable', () {
    testWidgets('taps anywhere on it, and only a growing one leaves a mark', (
      tester,
    ) async {
      var taps = 0;
      Widget card(bool grows) => host(
        Pressable(
          grows: grows,
          radius: 20,
          onTap: () => taps++,
          child: const SizedBox(width: 220, height: 90),
        ),
      );
      await tester.pumpWidget(card(false));
      await tester.tap(find.byType(Pressable));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(PressOrigin.take(), isNull);

      await tester.pumpWidget(card(true));
      final rect = tester.getRect(find.byType(Pressable));
      await tester.tap(find.byType(Pressable));
      await tester.pumpAndSettle();
      expect(taps, 2);
      expect(PressOrigin.take(), (rect, 20.0));
      // Se recoge una sola vez: la siguiente pantalla ya no nace de ahí.
      expect(PressOrigin.take(), isNull);
    });

    testWidgets('a mark goes stale if nothing opens right away', (
      tester,
    ) async {
      var now = DateTime(2026, 1, 1, 10);
      PressOrigin.clock = () => now;
      await tester.pumpWidget(
        host(
          Pressable(
            grows: true,
            onTap: () {},
            child: const SizedBox(width: 220, height: 90),
          ),
        ),
      );
      await tester.tap(find.byType(Pressable));
      await tester.pumpAndSettle();
      now = now.add(const Duration(seconds: 3));
      expect(PressOrigin.take(), isNull);

      await tester.tap(find.byType(Pressable));
      await tester.pumpAndSettle();
      now = now.add(const Duration(seconds: 1));
      expect(PressOrigin.take(), isNotNull);
    });
  });

  group('a page opened from a card', () {
    Widget app({bool still = false, bool grows = true}) => host(
      Builder(
        builder: (context) => Pressable(
          grows: grows,
          radius: 20,
          onTap: () => Navigator.of(context).push(
            pistoPageRoute<void>(
              (_) => const Scaffold(body: Center(child: Text('Detalle'))),
            ),
          ),
          child: const SizedBox(
            width: 200,
            height: 100,
            child: Center(child: Text('Tarjeta')),
          ),
        ),
      ),
      still: still,
    );
    // El marco que crece: el recorte más cercano a la página nueva.
    Finder frame() => find
        .ancestor(of: find.text('Detalle'), matching: find.byType(ClipRRect))
        .first;

    testWidgets('grows from the card and shrinks back into it', (tester) async {
      await tester.pumpWidget(app());
      final card = tester.getRect(find.byType(Pressable));
      final screen = Offset.zero & tester.getSize(find.byType(MaterialApp));
      await tester.tap(find.text('Tarjeta'));
      await tester.pump();
      await tester.pump();
      // Primer cuadro: exactamente donde estaba la tarjeta, con sus esquinas,
      // y todavía transparente: se ve la tarjeta de verdad, no un hueco.
      double paint() => tester
          .widget<ColoredBox>(
            find
                .descendant(of: frame(), matching: find.byType(ColoredBox))
                .first,
          )
          .color
          .a;
      expect(tester.getRect(frame()), card);
      expect(
        tester.widget<ClipRRect>(frame()).borderRadius,
        BorderRadius.circular(20),
      );
      expect(paint(), 0);
      await tester.pump(const Duration(milliseconds: 120));
      final middle = tester.getRect(frame());
      expect(middle.width, inExclusiveRange(card.width, screen.width));
      expect(middle.height, inExclusiveRange(card.height, screen.height));
      // Se la ve crecer: a los 120 ms ni sigue en la tarjeta ni ha llegado.
      expect(
        middle.width,
        inExclusiveRange(card.width * 1.2, screen.width * .8),
      );
      expect(paint(), 1);
      // Lo de debajo no se mueve mientras tanto.
      expect(tester.getCenter(find.text('Tarjeta')), card.center);
      await tester.pumpAndSettle();
      expect(tester.getRect(frame()), screen);
      expect(tester.widget<ClipRRect>(frame()).borderRadius, BorderRadius.zero);
      expect(find.text('Detalle').hitTestable(), findsOneWidget);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      final back = tester.getRect(frame());
      expect(back.width, lessThan(screen.width));
      expect(back.center.dy, closeTo(card.center.dy, 60));
      await tester.pumpAndSettle();
      expect(find.text('Detalle'), findsNothing);
      expect(find.text('Tarjeta').hitTestable(), findsOneWidget);
    });

    testWidgets('the page is laid out once, full size, and only scaled', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.tap(find.text('Tarjeta'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // Su tamaño de composición es ya el de la pantalla.
      expect(
        tester.getSize(find.byType(Scaffold).last),
        tester.getSize(find.byType(MaterialApp)),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('from anything else it comes in from the side', (tester) async {
      await tester.pumpWidget(app(grows: false));
      await tester.tap(find.text('Tarjeta'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        find.ancestor(
          of: find.text('Detalle'),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
      expect(tester.getTopLeft(find.byType(Scaffold).last).dx, greaterThan(0));
      await tester.pumpAndSettle();
    });

    testWidgets('just appears with reduced motion', (tester) async {
      await tester.pumpWidget(app(still: true));
      await tester.tap(find.text('Tarjeta'));
      await tester.pump();
      await tester.pump();
      expect(
        find.ancestor(
          of: find.text('Detalle'),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
      expect(
        tester.getRect(find.byType(Scaffold).last),
        Offset.zero & tester.getSize(find.byType(MaterialApp)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Detalle'), findsOneWidget);
    });
  });
}
