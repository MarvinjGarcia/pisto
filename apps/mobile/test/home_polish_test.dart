import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/charts/chart_colors.dart';
import 'package:money_manager/core/charts/daily_bars.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/tokens.g.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_dot.dart';
import 'package:money_manager/features/categories/category_icons.dart';
import 'package:money_manager/features/categories/category_presentation.dart';
import 'package:money_manager/features/home/home_balance.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_row.dart';
import 'package:money_manager/features/statistics/category_breakdown.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

import 'home_test.dart' show HomeFinance, owner;
import 'movements_test.dart' show record;
import 'quick_add_test.dart' show ScriptedMovements;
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

  group('Billetera', () {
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
              movements: ScriptedMovements([record(), record(kind: 'income')]),
              clock: () => DateTime(2026, 10, 10, 15),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the balance sits on the paper: no card, no gradient', (
      tester,
    ) async {
      await render(tester);
      // Antes el saldo vivía en una tarjeta sobre el papel más hondo del tema.
      expect(_box(PistoTokens.light.surfaceMuted), findsNothing);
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

    testWidgets('in dark mode it is just as flat', (tester) async {
      await render(tester, brightness: Brightness.dark);
      expect(_box(PistoTokens.dark.surfaceMuted), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the eye is not in Inicio: it moved to the top bar', (
      tester,
    ) async {
      await render(tester);
      expect(find.byTooltip('Ocultar saldos'), findsNothing);
      expect(find.byTooltip('Mostrar saldos'), findsNothing);
    });

    testWidgets('the balance sits in no bordered card', (tester) async {
      await render(tester);
      expect(
        find.descendant(
          of: find.byType(HomeBalance),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                // Un borde en los cuatro lados es una tarjeta.
                (widget.decoration as BoxDecoration).border?.isUniform == true,
          ),
        ),
        findsNothing,
      );
    });

    testWidgets('the order is balance, what is left, wallet, then movements', (
      tester,
    ) async {
      await render(tester);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      expect(
        top(find.text('Tienes en total')),
        lessThan(top(find.textContaining('Te quedan'))),
      );
      expect(
        top(find.textContaining('Te quedan')),
        lessThan(top(find.text('Saldo disponible'))),
      );
      expect(
        top(find.text('Saldo disponible')),
        lessThan(top(find.text('Últimos movimientos'))),
      );
    });

    testWidgets('the month, categories and accounts no longer weigh it down', (
      tester,
    ) async {
      await render(tester);
      expect(find.text('Tu mes de un vistazo'), findsNothing);
      expect(find.text('Tus gastos'), findsNothing);
      expect(find.text('Ver análisis'), findsNothing);
      expect(find.text('Cuentas'), findsNothing);
      expect(find.byType(CategoryBreakdown), findsNothing);
      expect(find.byType(DailyBars), findsNothing);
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

    testWidgets('two categories that look alike do not share a slice colour', (
      tester,
    ) async {
      final alike = [
        _category('a', 'Alimentación', color: '#2f6fb3', icon: 'utensils'),
        // Casi el mismo azul que la primera.
        _category('b', 'Transporte', color: '#2f6fb5', icon: 'car'),
        _category('c', 'Salud', color: '#a9507f', icon: 'heart'),
      ];
      await render(tester, alike, compact: true);
      expect(_box(categoryColor('#2f6fb3')), findsOneWidget);
      expect(_box(categoryColor('#2f6fb5')), findsNothing);
      // La segunda entra con el color de la paleta de la gráfica.
      expect(_box(ChartColors.slice(1, Brightness.light)), findsOneWidget);
      // En la lista, donde cada renglón lleva su icono, la barra es siempre del
      // color de su ficha.
      await render(tester, alike);
      expect(bar(categoryColor('#2f6fb3')), findsOneWidget);
      expect(bar(categoryColor('#2f6fb5')), findsOneWidget);
    });

    testWidgets('without categories the chart palette is used', (tester) async {
      await render(tester, const []);
      for (var rank = 0; rank < 3; rank++) {
        expect(bar(ChartColors.slice(rank, Brightness.light)), findsOneWidget);
      }
    });
  });
}
