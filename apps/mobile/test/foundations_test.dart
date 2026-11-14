import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/money_format.dart';
import 'package:money_manager/core/motion/motion.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/money_text.dart';
import 'package:money_manager/core/widgets/screen_title.dart';
import 'package:money_manager/core/widgets/title_bar.dart';

Widget _app(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: pistoTheme(Brightness.light),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: page!,
  ),
  home: child,
);

void main() {
  group('SpringCurve', () {
    const spring = PistoMotion.spring;
    test('starts at 0, ends exactly at 1 and overshoots a little', () {
      expect(spring.transform(0), 0);
      expect(spring.transform(1), 1);
      final peak = [for (var i = 1; i < 100; i++) spring.transform(i / 100)]
          .reduce((a, b) => a > b ? a : b);
      expect(peak, greaterThan(1));
      expect(peak, lessThan(1.06));
    });
  });

  group('moneyParts', () {
    for (final (value, currency, signed) in [
      (12324200, 'HNL', false),
      (-1675100, 'HNL', false),
      (120000, 'USD', false),
      (5000, 'EUR', true),
      (0, 'GTQ', false),
    ]) {
      test('$value $currency joins back to formatAmount', () {
        final minor = BigInt.from(value);
        final parts = moneyParts(minor, currency, signed: signed);
        expect(
          '${parts.lead}${parts.units}${parts.cents}',
          formatAmount(minor, currency, signed: signed),
        );
        expect(parts.cents, startsWith('.'));
      });
    }
  });

  group('MoneyText', () {
    testWidgets('reads as the plain amount and speaks it once', (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: MoneyText(
              BigInt.from(12324200),
              'HNL',
              semanticsPrefix: 'Saldo total',
            ),
          ),
        ),
      );
      expect(find.text('L 123,242.00'), findsOneWidget);
      expect(find.bySemanticsLabel('Saldo total L 123,242.00'), findsOneWidget);
    });

    testWidgets('rolls from the old value to the new one, ending exact', (
      tester,
    ) async {
      Widget at(int value) =>
          _app(Scaffold(body: MoneyText(BigInt.from(value), 'HNL')));
      await tester.pumpWidget(at(10000));
      await tester.pumpWidget(at(50000));
      await tester.pump(const Duration(milliseconds: 200));
      final midway = tester
          .widget<Text>(find.byType(Text))
          .textSpan!
          .toPlainText();
      expect(midway, isNot('L 500.00'));
      expect(midway, isNot('L 100.00'));
      await tester.pumpAndSettle();
      expect(find.text('L 500.00'), findsOneWidget);
    });

    testWidgets('with reduced motion the new value lands at once', (
      tester,
    ) async {
      Widget at(int value) => _app(
        Scaffold(body: MoneyText(BigInt.from(value), 'HNL')),
        reduceMotion: true,
      );
      await tester.pumpWidget(at(10000));
      await tester.pumpWidget(at(50000));
      await tester.pump();
      expect(find.text('L 500.00'), findsOneWidget);
    });

    testWidgets('hidden shows the mask and never the amount', (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: MoneyText(
              BigInt.from(12324200),
              'HNL',
              hidden: true,
              countOnAppear: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('123'), findsNothing);
      expect(find.textContaining('••••'), findsOneWidget);
    });
  });

  group('title bar', () {
    testWidgets('a hosted ScreenTitle is not drawn twice', (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: ScreenTitleHost(child: ScreenTitle('Movimientos')),
          ),
        ),
      );
      expect(find.text('Movimientos'), findsNothing);
    });

    testWidgets('PistoPage shows the small title only after scrolling', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          PistoPage(
            child: ListView(
              children: [
                const ScreenTitle('Cuentas'),
                for (var i = 0; i < 40; i++)
                  SizedBox(height: 60, child: Text('Fila $i')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // La barra pequeña de arriba (no la línea del título grande).
      final small = find.descendant(
        of: find.byType(CollapsedTitle),
        matching: find.text('Cuentas'),
      );
      // Arriba del todo, solo el título grande de la página.
      expect(small, findsNothing);

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 100));
      expect(small, findsOneWidget); // ya entrando
      await tester.pumpAndSettle();
      expect(small, findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(small, findsNothing);
    });
  });
}
