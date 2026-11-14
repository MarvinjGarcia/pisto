import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/home/home_spend_bar.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

CategoryTotal row(String id, String amount) => CategoryTotal({
  'currency': 'HNL',
  'kind': 'expense',
  'id': id,
  'name': id,
  'amount': amount,
  'count': 1,
});

void main() {
  test(
    'groups the tail exactly without converting monetary values to double',
    () {
      final rows = [
        row('a', '900719925474099101'),
        row('b', '300'),
        row('c', '200'),
        row('d', '100'),
        row('zero', '0'),
      ];
      final groups = homeExpenseGroups(rows, const [], Brightness.light);
      expect(groups.map((g) => g.label), ['a', 'b', 'Otros']);
      expect(groups.last.amount, BigInt.from(300));
      expect(
        groups.fold(BigInt.zero, (sum, g) => sum + g.amount),
        BigInt.parse('900719925474099701'),
      );
      expect(
        homeExpenseGroups([row('z', '0')], const [], Brightness.light),
        isEmpty,
      );
    },
  );

  final groups = [
    HomeExpenseGroup('food', 'Alimentación', BigInt.from(7500), Colors.green),
    HomeExpenseGroup(
      'transport',
      'Transporte',
      BigInt.from(2500),
      Colors.orange,
    ),
  ];

  Future<void> render(
    WidgetTester tester, {
    bool reduced = false,
    bool hidden = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: Scaffold(
          body: SizedBox(
            width: 350,
            child: HomeSpendBar(
              groups: groups,
              currency: 'HNL',
              hidden: hidden,
            ),
          ),
        ),
      ),
    );
  }

  AnimationController reveal(WidgetTester tester) =>
      tester
              .widget<AnimatedBuilder>(
                find.byKey(const ValueKey('home-spend-reveal')),
              )
              .animation
          as AnimationController;

  testWidgets(
    'entrance draws once, completes and does not replay on selection or refresh',
    (tester) async {
      await render(tester);
      final animation = reveal(tester);
      expect(animation.value, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(animation.value, greaterThan(0));
      expect(animation.value, lessThan(1));
      await tester.pumpAndSettle();
      expect(animation.value, 1);
      await tester.tap(find.text('Transporte'));
      await tester.pumpAndSettle();
      expect(
        find.text('Transporte · 25.0 % del gasto mensual'),
        findsOneWidget,
      );
      expect(animation.value, 1);
      await render(tester);
      expect(reveal(tester), same(animation));
      expect(animation.value, 1);
    },
  );

  testWidgets('reduced motion shows the complete bar immediately', (
    tester,
  ) async {
    await render(tester, reduced: true);
    expect(reveal(tester).value, 1);
    expect(reveal(tester).isAnimating, false);
  });

  testWidgets(
    'tapping a painted segment selects it and a second tap resets it',
    (tester) async {
      await render(tester);
      await tester.pumpAndSettle();
      // Alimentación ocupa el primer 75 % de la barra.
      final bar = tester.getRect(
        find.byKey(const ValueKey('home-spend-bar-touch')),
      );
      final inFood = Offset(bar.left + bar.width * .3, bar.center.dy);
      await tester.tapAt(inFood);
      await tester.pumpAndSettle();
      expect(
        find.text('Alimentación · 75.0 % del gasto mensual'),
        findsOneWidget,
      );
      await tester.tapAt(inFood);
      await tester.pumpAndSettle();
      expect(find.text('Distribución de tus gastos del mes'), findsOneWidget);
    },
  );

  testWidgets(
    'privacy removes proportions and amounts, including while selecting',
    (tester) async {
      await render(tester, hidden: true);
      await tester.pumpAndSettle();
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining(RegExp(r'\d+\.\d\d')), findsNothing);
      expect(find.byKey(const ValueKey('home-spend-bar-touch')), findsNothing);
      await tester.tap(find.text('Transporte'));
      await tester.pumpAndSettle();
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('••••'), findsNWidgets(2));
    },
  );
}
