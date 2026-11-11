import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/charts/chart_colors.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/core/theme/tokens.g.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_dot.dart';
import 'package:money_manager/features/categories/category_icons.dart';
import 'package:money_manager/features/categories/category_presentation.dart';
import 'package:money_manager/features/home/home_balance_card.dart';
import 'package:money_manager/features/home/home_month_summary.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/home/home_spending.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_row.dart';
import 'package:money_manager/features/statistics/category_breakdown.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

import 'home_layout_test.dart' show PreviewStatistics;
import 'home_test.dart' show HomeFinance, account, owner;
import 'movements_test.dart' show record;
import 'statistics_test.dart' show FakeStatistics;

Category _category(String id, String name, {String? color, String? icon}) =>
    Category(
      id: id,
      name: name,
      kind: 'expense',
      color: color,
      icon: icon,
      archived: false,
    );

Finder _circle(Color color) => find.byWidgetPredicate((widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  return decoration is BoxDecoration &&
      decoration.shape == BoxShape.circle &&
      decoration.color == color;
});

Finder _box(Color color) => find.byWidgetPredicate((widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  return decoration is BoxDecoration && decoration.color == color;
});

void main() {
  group('the same category looks the same everywhere', () {
    test('a saved icon is kept and a missing one is proposed by name', () {
      final saved = _category('a', 'Comida', color: '#1d7a50', icon: 'car');
      expect(
        presentedCategory(category: saved, name: 'Comida', kind: 'expense'),
        same(saved),
      );
      final bare = presentedCategory(
        category: _category('b', 'Comida'),
        name: 'Comida',
        kind: 'expense',
      );
      expect(bare.icon, isNotNull);
      expect(bare.icon, isNot(genericCategoryIcon));
      expect(categoryIconIndex, contains(bare.icon));
    });

    test('unknown names still get a generic expense or income icon', () {
      final spend = presentedCategory(
        category: null,
        name: 'zzz sin pista',
        kind: 'expense',
      );
      final earn = presentedCategory(
        category: null,
        name: 'zzz sin pista',
        kind: 'income',
      );
      expect(spend.icon, 'receipt');
      expect(earn.icon, 'banknote');
    });

    test('transfers and opening balances have no category', () {
      final transfer = Movement(record()..['kind'] = 'transfer');
      final opening = Movement(record()..['kind'] = 'opening_balance');
      expect(movementCategory(transfer, const {}), isNull);
      expect(movementCategory(opening, const {}), isNull);
      expect(movementCategory(Movement(record()), const {}), isNotNull);
    });

    testWidgets('a movement row draws an icon, not an initial, like Home', (
      tester,
    ) async {
      // La categoría guardada no tiene icono: antes Movimientos dibujaba «C».
      final movement = Movement(record());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MovementRow(
              movement: movement,
              category: movementCategory(movement, {
                'food': _category('food', 'Comida'),
              }),
              onTap: () {},
            ),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(CategoryDot),
          matching: find.byType(Icon),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(CategoryDot), matching: find.text('C')),
        findsNothing,
      );
    });
  });

  group('Inicio', () {
    late FakeStatistics statistics;
    late PrivacyController privacy;
    setUp(() {
      statistics = FakeStatistics();
      privacy = PrivacyController(MemoryUsageStore());
    });

    Future<void> render(
      WidgetTester tester, {
      HomeFinance? finance,
      Brightness brightness = Brightness.light,
    }) async {
      tester.view.physicalSize = const Size(390, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(brightness),
          builder: (context, child) =>
              PrivacyScope(controller: privacy, child: child!),
          home: Scaffold(
            body: HomeScreen(
              workspace: owner,
              finance: finance ?? HomeFinance(),
              statistics: statistics,
              greeting: 'Marvin',
              clock: () => DateTime(2026, 10, 10, 15),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the balance is a solid light card, not a gradient', (
      tester,
    ) async {
      await render(tester);
      // El papel más hondo del tema: un escalón por debajo de las tarjetas.
      expect(_box(PistoTokens.light.surfaceMuted), findsOneWidget);
      // Nada oscuro como fondo de la tarjeta (antes era tinta).
      expect(_box(PistoTokens.light.text), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).gradient != null,
        ),
        findsNothing,
      );
    });

    testWidgets('in dark mode it sits on the same elevated surface', (
      tester,
    ) async {
      await render(tester, brightness: Brightness.dark);
      expect(_box(PistoTokens.dark.surfaceMuted), findsOneWidget);
    });

    testWidgets('the month marks expenses in ink, never in red', (
      tester,
    ) async {
      await render(tester);
      expect(_circle(PistoColors.light.expense), findsOneWidget);
      expect(_circle(PistoColors.light.negative), findsNothing);
    });

    testWidgets('the month says which period it is compared with', (
      tester,
    ) async {
      await render(tester);
      // Una frase, con la dirección, la diferencia y el tramo: «↑ L 3.00 más que
      // el período anterior (21 sep – 30 sep)».
      expect(
        find.textContaining(
          RegExp(r'^[↑↓] .+ (más|menos) que el período anterior \(21 sep\w* – 30 sep\w*\)$'),
        ),
        findsOneWidget,
      );
      // El viejo «más · vs.» ya no se escribe.
      expect(find.textContaining('· vs.'), findsNothing);
    });

    testWidgets(
      'a rising balance keeps its comparison in the pill, not a caption',
      (tester) async {
        statistics = PreviewStatistics();
        await render(tester);
        expect(find.textContaining('24.2'), findsOneWidget);
        final tip = find.byWidgetPredicate(
          (widget) =>
              widget is Tooltip &&
              (widget.message ?? '').contains('que el período anterior'),
        );
        expect(tip, findsOneWidget);
        // La comparación ya no ocupa una línea bajo el neto.
        expect(find.textContaining('que el período anterior'), findsNothing);
      },
    );

    testWidgets('the eye sits in the balance card, not beside the greeting', (
      tester,
    ) async {
      await render(tester);
      expect(
        find.descendant(
          of: find.byType(HomeBalanceCard),
          matching: find.byTooltip('Ocultar saldos'),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'the month and the spending sit on the paper, in no bordered card',
      (tester) async {
        await render(tester);
        for (final section in [HomeMonthSummary, HomeSpending]) {
          expect(
            find.descendant(
              of: find.byType(section),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Container &&
                    widget.decoration is BoxDecoration &&
                    // Un borde en los cuatro lados es una tarjeta; la línea fina
                    // de un divisor (solo abajo) no lo es.
                    (widget.decoration as BoxDecoration).border?.isUniform ==
                        true,
              ),
            ),
            findsNothing,
            reason: '$section no lleva tarjeta con borde',
          );
        }
      },
    );

    testWidgets('spending comes right after the month, then movements', (
      tester,
    ) async {
      await render(tester);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Este mes'), lessThan(top('Tus gastos')));
      expect(top('Tus gastos'), lessThan(top('Cuentas')));
    });

    testWidgets('accounts are one grouped list and show only what adds', (
      tester,
    ) async {
      await render(tester);
      // Una lista, no un carrusel de tarjetas: nada que desplazar de lado.
      final strip = find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      );
      expect(strip, findsNothing);
      // Todas son de la moneda que se ve: el código no se repite en cada una.
      expect(find.text('Otra · HNL'), findsNothing);
      expect(find.text('Otra'), findsWidgets);
    });

    testWidgets('an account in another currency names it', (tester) async {
      await render(
        tester,
        finance: HomeFinance([
          account('cash', 'Efectivo', 'HNL', 10000, kind: 'cash'),
          account('usd', 'Dólares', 'USD', 25000, kind: 'bank'),
        ]),
      );
      final strip = find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      );
      expect(strip, findsNothing);
      // «Efectivo» ya dice el tipo; «Dólares» es de otra moneda y lo indica.
      expect(find.text('Cuenta bancaria · USD'), findsOneWidget);
      expect(find.text('Efectivo'), findsOneWidget);
    });
  });

  group('categories keep their colour in the charts', () {
    final rows = [
      CategoryTotal({
        'currency': 'HNL',
        'kind': 'expense',
        'id': 'a',
        'name': 'Alimentación',
        'amount': '30000',
        'count': 3,
      }),
      CategoryTotal({
        'currency': 'HNL',
        'kind': 'expense',
        'id': 'b',
        'name': 'Transporte',
        'amount': '20000',
        'count': 2,
      }),
      CategoryTotal({
        'currency': 'HNL',
        'kind': 'expense',
        'id': 'c',
        'name': 'Salud',
        'amount': '10000',
        'count': 1,
      }),
    ];

    Future<void> render(
      WidgetTester tester,
      List<Category> categories, {
      bool compact = false,
    }) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: CategoryBreakdown(
                rows: rows,
                currency: 'HNL',
                kind: 'expense',
                categories: categories,
                compact: compact,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder bar(Color color) => find.byWidgetPredicate(
      (widget) => widget is LinearProgressIndicator && widget.color == color,
    );

    testWidgets('the ranking bars use the category colour', (tester) async {
      await render(tester, [
        _category('a', 'Alimentación', color: '#d9622b', icon: 'utensils'),
        _category('b', 'Transporte', color: '#2f6fb3', icon: 'car'),
        _category('c', 'Salud', color: '#a9507f', icon: 'heart'),
      ]);
      for (final hex in ['#d9622b', '#2f6fb3', '#a9507f']) {
        expect(bar(categoryColor(hex)), findsOneWidget, reason: 'barra $hex');
      }
    });

    testWidgets('every ranking bar has the same track, so they compare', (
      tester,
    ) async {
      await render(tester, [
        _category('a', 'Alimentación', color: '#d9622b', icon: 'utensils'),
        _category('b', 'Transporte', color: '#2f6fb3', icon: 'car'),
        _category('c', 'Salud', color: '#a9507f', icon: 'heart'),
      ]);
      // El texto del reparto («50.0 %» frente a «16.7 %») no puede acortar la
      // pista de una barra: todas terminan en el mismo punto.
      final widths = {
        for (final element in find.byType(LinearProgressIndicator).evaluate())
          tester.getSize(find.byWidget(element.widget)).width,
      };
      expect(widths, hasLength(1));
    });

    testWidgets('the full view has a ranking and no duplicate legend', (
      tester,
    ) async {
      await render(tester, [
        _category('a', 'Alimentación', color: '#d9622b', icon: 'utensils'),
        _category('b', 'Transporte', color: '#2f6fb3', icon: 'car'),
        _category('c', 'Salud', color: '#a9507f', icon: 'heart'),
      ]);
      // Un solo texto por categoría: el de la lista, no uno más en una leyenda.
      for (final name in ['Alimentación', 'Transporte', 'Salud']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
    });

    testWidgets('the compact view keeps a legend in the same colours', (
      tester,
    ) async {
      await render(tester, [
        _category('a', 'Alimentación', color: '#d9622b', icon: 'utensils'),
        _category('b', 'Transporte', color: '#2f6fb3', icon: 'car'),
        _category('c', 'Salud', color: '#a9507f', icon: 'heart'),
      ], compact: true);
      for (final hex in ['#d9622b', '#2f6fb3', '#a9507f']) {
        expect(
          _box(categoryColor(hex)),
          findsOneWidget,
          reason: 'leyenda $hex',
        );
      }
    });

    testWidgets('two categories that look alike do not share a colour', (
      tester,
    ) async {
      await render(tester, [
        _category('a', 'Alimentación', color: '#2f6fb3', icon: 'utensils'),
        // Casi el mismo azul que la primera.
        _category('b', 'Transporte', color: '#2f6fb5', icon: 'car'),
        _category('c', 'Salud', color: '#a9507f', icon: 'heart'),
      ]);
      expect(bar(categoryColor('#2f6fb3')), findsOneWidget);
      expect(bar(categoryColor('#2f6fb5')), findsNothing);
      // La segunda entra con el color de la paleta de la gráfica.
      expect(bar(ChartColors.slice(1, Brightness.light)), findsOneWidget);
    });

    testWidgets('without categories the chart palette is used', (tester) async {
      await render(tester, const []);
      for (var rank = 0; rank < 3; rank++) {
        expect(bar(ChartColors.slice(rank, Brightness.light)), findsOneWidget);
      }
    });
  });
}
