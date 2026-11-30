import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_loader.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget loader, {
    bool reduce = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: pistoTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
        child: child!,
      ),
      home: Scaffold(body: Center(child: loader)),
    ),
  );

  testWidgets('animates and says it is loading', (tester) async {
    await pump(tester, const PistoLoader());
    expect(tester.hasRunningAnimations, isTrue);
    expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
    expect(tester.getSize(find.byType(PistoLoader)), const Size(32, 32));
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('small inside a button, with its own label', (tester) async {
    await pump(
      tester,
      FilledButton(
        onPressed: () {},
        child: const PistoLoader(size: 16, label: 'Guardando'),
      ),
    );
    expect(find.bySemanticsLabel('Guardando'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('stands still with reduced motion', (tester) async {
    await pump(tester, const PistoLoader(), reduce: true);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
  });
}
