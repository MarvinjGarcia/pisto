import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/motion/flight.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/core/widgets/pisto_refresh.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget home, {bool reduceMotion = false}) => MaterialApp(
  theme: pistoTheme(Brightness.light),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: child!,
  ),
  home: home,
);

void main() {
  group('icon flight', () {
    testWidgets('flies from the anchor to the target and then lands', (
      tester,
    ) async {
      final target = GlobalKey();
      final flying = ValueNotifier(false);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Stack(
              children: [
                const Positioned(
                  left: 20,
                  top: 400,
                  child: FlightAnchor(
                    id: 'row',
                    child: SizedBox.square(dimension: 40),
                  ),
                ),
                Positioned(
                  left: 200,
                  top: 100,
                  child: SizedBox.square(key: target, dimension: 56),
                ),
              ],
            ),
          ),
        ),
      );
      final from = FlightAnchor.rectOf('row')!;
      expect(from, const Rect.fromLTWH(20, 400, 40, 40));
      final context = tester.element(find.byType(Scaffold));
      final flight = flyBetween(
        context: context,
        from: from,
        target: target,
        flying: flying,
        child: const ColoredBox(key: ValueKey('copy'), color: Colors.orange),
      );
      await tester.pump();
      expect(flying.value, isTrue);
      await tester.pump(const Duration(milliseconds: 230));
      final midway = tester.getRect(find.byKey(const ValueKey('copy')));
      // A medio camino: entre el origen y el destino.
      expect(midway.left, greaterThan(from.left));
      expect(midway.left, lessThan(200));
      await tester.pumpAndSettle();
      await flight;
      expect(flying.value, isFalse);
      expect(find.byKey(const ValueKey('copy')), findsNothing);
    });

    testWidgets('with reduced motion it does not fly', (tester) async {
      final flying = ValueNotifier(true);
      await tester.pumpWidget(_app(const Scaffold(), reduceMotion: true));
      await flyBetween(
        context: tester.element(find.byType(Scaffold)),
        from: Rect.zero,
        target: GlobalKey(),
        flying: flying,
        child: const SizedBox(key: ValueKey('copy')),
      );
      expect(flying.value, isFalse);
      expect(find.byKey(const ValueKey('copy')), findsNothing);
    });
  });

  testWidgets('the + turns into × while its sheet is open', (tester) async {
    Future<void> render(bool open) => tester.pumpWidget(
      _app(
        Scaffold(
          body: Center(
            child: NewMovementButton(onPressed: () {}, open: open),
          ),
        ),
      ),
    );
    double turns() =>
        tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns;
    await render(false);
    expect(turns(), 0);
    await render(true);
    await tester.pumpAndSettle();
    expect(turns(), .125);
  });

  testWidgets('pulling down shows the mascot and refreshes', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var refreshed = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: PistoRefresh(
            onRefresh: () async => refreshed++,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < 30; i++)
                  SizedBox(height: 50, child: Text('Fila $i')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.fling(find.text('Fila 0'), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mark = find.byKey(pistoRefreshMarkKey);
    expect(mark, findsOneWidget);
    expect(
      find.descendant(of: mark, matching: find.byType(Image)),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(refreshed, 1);
    // Sin mascota, la «p» de siempre.
    await MascotStore.instance.choose(null);
    addTearDown(MascotStore.instance.reset);
    await tester.pump();
    expect(mark, findsOneWidget);
    expect(
      find.descendant(of: mark, matching: find.byType(Image)),
      findsNothing,
    );
  });

  testWidgets('scrolling down from the top does not bring the refresh mark', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PistoRefresh(
            onRefresh: () async {},
            child: ListView(
              children: [
                for (var i = 0; i < 30; i++)
                  SizedBox(height: 50, child: Text('Fila $i')),
              ],
            ),
          ),
        ),
      ),
    );
    double shown() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byKey(pistoRefreshMarkKey),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    final finger = await tester.startGesture(const Offset(200, 400));
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
      expect(shown(), 0);
    }
    await finger.up();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    // Jalando de verdad sí asoma.
    final pull = await tester.startGesture(const Offset(200, 200));
    for (var i = 0; i < 4; i++) {
      await pull.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(shown(), 1);
    await pull.up();
    await tester.pumpAndSettle();
  });
}
