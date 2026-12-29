import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/motion/sheets.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';

Widget app({bool still = false}) => MaterialApp(
  theme: pistoTheme(Brightness.light),
  builder: (context, home) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    child: home!,
  ),
  home: SheetBackdrop(
    child: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showPistoSheet<void>(
              context: context,
              builder: (context) => SizedBox(
                height: 300,
                child: Center(
                  child: TextButton(
                    onPressed: () => showPistoSheet<void>(
                      context: context,
                      builder: (_) => const SizedBox(
                        height: 200,
                        child: Center(child: Text('Segunda')),
                      ),
                    ),
                    child: const Text('Otra hoja'),
                  ),
                ),
              ),
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  double scale(WidgetTester tester) => tester
      .widget<Transform>(
        find
            .descendant(
              of: find.byType(SheetBackdrop),
              matching: find.byType(Transform),
            )
            .first,
      )
      .transform
      .entry(0, 0);
  ClipRRect clip(WidgetTester tester) => tester.widget<ClipRRect>(
    find
        .descendant(
          of: find.byType(SheetBackdrop),
          matching: find.byType(ClipRRect),
        )
        .first,
  );

  testWidgets('the app recedes behind a sheet and comes back when it closes', (
    tester,
  ) async {
    const back = 1 - SheetBackdrop.recede;
    await tester.pumpWidget(app());
    expect(SheetDepth.value.value, 0);
    expect(scale(tester), 1);
    expect(clip(tester).clipBehavior, Clip.none);
    final behind = tester.element(find.text('Abrir'));

    await tester.tap(find.text('Abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(SheetDepth.value.value, inExclusiveRange(0, 1));
    expect(scale(tester), inExclusiveRange(back, 1));
    await tester.pumpAndSettle();
    expect(SheetDepth.value.value, 1);
    // Se nota: la app queda claramente más pequeña, con las esquinas redondas.
    expect(scale(tester), closeTo(back, .0001));
    expect(back, lessThan(.93));
    expect(clip(tester).borderRadius, BorderRadius.circular(34));
    expect(clip(tester).clipBehavior, Clip.antiAlias);
    // La pantalla de detrás es la misma: no se reconstruyó desde cero.
    expect(tester.element(find.text('Abrir', skipOffstage: false)), behind);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(scale(tester), inExclusiveRange(back, 1));
    await tester.pumpAndSettle();
    expect(SheetDepth.value.value, 0);
    expect(scale(tester), 1);
    expect(clip(tester).clipBehavior, Clip.none);
  });

  testWidgets('with one sheet over another the app stays back until both go', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Otra hoja'));
    await tester.pumpAndSettle();
    expect(find.text('Segunda'), findsOneWidget);
    expect(SheetDepth.value.value, 1);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await tester.pumpAndSettle();
    expect(SheetDepth.value.value, 1, reason: 'queda la primera');
    navigator.pop();
    await tester.pumpAndSettle();
    expect(SheetDepth.value.value, 0);
  });

  testWidgets('a sheet torn down with the app does not leave it receded', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(SheetDepth.value.value, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(SheetDepth.value.value, 0);
  });

  testWidgets('the sheet is seen rising: a soft start and a long landing', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final screen = tester.getSize(find.byType(MaterialApp)).height;
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    final start = tester.getTopLeft(find.text('Otra hoja')).dy;
    expect(start, greaterThanOrEqualTo(screen), reason: 'sale de abajo');
    final tops = <int, double>{};
    for (var ms = 50; ms <= 500; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      tops[ms] = tester.getTopLeft(find.text('Otra hoja')).dy;
    }
    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(find.text('Otra hoja')).dy;
    // Cuánto subió, de 0 a 1.
    double risen(int ms) => (start - tops[ms]!) / (start - rest);
    // No salta: a la décima de segundo va por menos de la mitad, y a media
    // subida todavía le queda camino a la vista.
    expect(risen(100), inExclusiveRange(.1, .5));
    expect(risen(250), inExclusiveRange(.6, .95));
    expect(risen(350), lessThan(1));
    for (var ms = 100; ms <= 500; ms += 50) {
      expect(risen(ms), greaterThanOrEqualTo(risen(ms - 50)), reason: '$ms ms');
    }
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('with reduced motion the sheet is just there and nothing moves', (
    tester,
  ) async {
    await tester.pumpWidget(app(still: true));
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Otra hoja').hitTestable(), findsOneWidget);
    // Ya está en su sitio: no sube.
    final top = tester.getTopLeft(find.text('Otra hoja')).dy;
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getTopLeft(find.text('Otra hoja')).dy, top);
    expect(scale(tester), 1);
    expect(clip(tester).clipBehavior, Clip.none);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump();
    expect(find.text('Otra hoja'), findsNothing);
    expect(SheetDepth.value.value, 0);
  });
}
