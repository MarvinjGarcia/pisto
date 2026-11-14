import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/statistics/stat_trio.dart';

void main() {
  final theme = pistoTheme(Brightness.light);

  Future<void> render(WidgetTester tester, {bool hidden = false}) async {
    var selected = StatMetric.expense;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => StatTrio(
              income: BigInt.from(2800000),
              expense: BigInt.from(1679600),
              net: BigInt.from(1120400),
              currency: 'HNL',
              hidden: hidden,
              selected: selected,
              onSelected: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// El color de relleno de la ficha que contiene [label].
  Color? fill(WidgetTester tester, String label) {
    final box = tester.widget<AnimatedContainer>(
      find.ancestor(
        of: find.text(label),
        matching: find.byType(AnimatedContainer),
      ),
    );
    return (box.decoration! as BoxDecoration).color;
  }

  testWidgets('the chosen tile is filled with ink and the choice moves', (
    tester,
  ) async {
    await render(tester);
    final ink = theme.colorScheme.onSurface;
    expect(fill(tester, 'Gastos'), ink);
    expect(fill(tester, 'Ingresos'), isNot(ink));

    await tester.tap(find.text('Ingresos'));
    await tester.pumpAndSettle();
    expect(fill(tester, 'Ingresos'), ink);
    expect(fill(tester, 'Gastos'), isNot(ink));
    expect(
      tester.getSemantics(find.text('Ingresos')),
      isSemantics(
        isButton: true,
        isSelected: true,
        label: 'Ingresos\nL 28,000.00',
      ),
    );
  });

  testWidgets('hidden amounts never show on any tile', (tester) async {
    await render(tester, hidden: true);
    expect(find.textContaining(RegExp(r'\d\.\d\d')), findsNothing);
    expect(find.text('••••'), findsNWidgets(3));
  });
}
