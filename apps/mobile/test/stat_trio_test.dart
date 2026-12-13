import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/features/statistics/stat_trio.dart';

void main() {
  final theme = pistoTheme(Brightness.light);

  Future<void> render(
    WidgetTester tester, {
    bool hidden = false,
    BigInt? net,
  }) async {
    var selected = StatMetric.expense;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => StatTrio(
              income: BigInt.from(2800000),
              expense: BigInt.from(1250500),
              net: net ?? BigInt.from(1549500),
              currency: 'HNL',
              hidden: hidden,
              selected: selected,
              comparisons: const {StatMetric.expense: '↑ 5.0 % más'},
              onSelected: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Color? colorOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style?.color;

  testWidgets('says what came in, went out and was left', (tester) async {
    await render(tester);
    expect(find.text('Entró'), findsOneWidget);
    expect(find.text('Salió'), findsOneWidget);
    expect(find.text('Quedó'), findsOneWidget);
    expect(find.text('L 28,000.00'), findsOneWidget);
    expect(find.text('L 12,505.00'), findsOneWidget);
    expect(find.text('L 15,495.00'), findsOneWidget);
    // Lo que entró, en el verde de ingresos.
    expect(colorOf(tester, 'L 28,000.00'), PistoColors.light.income);
    expect(colorOf(tester, 'L 12,505.00'), theme.colorScheme.onSurface);
    // La comparación vive en la ayuda de su columna.
    expect(find.byTooltip('↑ 5.0 % más'), findsOneWidget);
  });

  testWidgets('a negative remainder is red', (tester) async {
    await render(tester, net: BigInt.from(-1000));
    expect(colorOf(tester, '−L 10.00'), PistoColors.light.negative);
  });

  testWidgets('came in and went out choose; the choice is announced', (
    tester,
  ) async {
    await render(tester);
    final ink = theme.colorScheme.onSurface;
    expect(colorOf(tester, 'Salió'), ink);
    expect(colorOf(tester, 'Entró'), isNot(ink));

    await tester.tap(find.text('Entró'));
    await tester.pumpAndSettle();
    expect(colorOf(tester, 'Entró'), ink);
    expect(colorOf(tester, 'Salió'), isNot(ink));
    expect(
      tester.getSemantics(find.text('Entró')),
      isSemantics(
        isButton: true,
        isSelected: true,
        label: 'Entró\nL 28,000.00',
      ),
    );
    // Lo que quedó solo se muestra: no es una opción.
    await tester.tap(find.text('Quedó'));
    await tester.pumpAndSettle();
    expect(colorOf(tester, 'Entró'), ink);
  });

  testWidgets('hidden amounts never show in any column', (tester) async {
    await render(tester, hidden: true);
    expect(find.textContaining(RegExp(r'\d\.\d\d')), findsNothing);
    expect(find.text('••••'), findsNWidgets(3));
  });
}
