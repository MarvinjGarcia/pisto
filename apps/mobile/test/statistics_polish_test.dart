import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'statistics_test.dart'
    show FakeStatistics, MultiFinance, reportJson, space, today;
import 'widget_test.dart' show FakeFinance;

/// Una serie mensual de mayo a octubre: octubre (el mes en curso) es el que
/// menos gastó, L 12,505.00.
class _MonthStatistics extends FakeStatistics {
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final data = reportJson(filters);
    if (!filters.containsKey('compare')) {
      final to = DateTime.parse(filters['to']!);
      const spent = [1560000, 1920000, 1400000, 2080000, 1760000, 1250500];
      data['series'] = [
        for (var i = 0; i < spent.length; i++)
          {
            'period':
                '${DateTime(to.year, to.month - 5 + i).toIso8601String().substring(0, 7)}-01',
            'currency': 'HNL',
            'income': '2800000',
            'expense': '${spent[i]}',
            'net': '${2800000 - spent[i]}',
          },
      ];
    }
    return Statistics(data);
  }
}

/// Un periodo sin un solo gasto (hay ingresos).
class _NoSpending extends FakeStatistics {
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final data = reportJson(filters);
    data['categories'] = [
      for (final row in data['categories'] as List)
        if ((row as Map)['kind'] != 'expense') row,
    ];
    return Statistics(data);
  }
}

/// Siete categorías de gasto, de mayor a menor.
class _ManyCategories extends FakeStatistics {
  static const names = [
    'Hogar',
    'Compras',
    'Alimentación',
    'Transporte',
    'Salud',
    'Ocio',
    'Varios',
  ];
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final data = reportJson(filters);
    data['categories'] = [
      for (final (i, name) in names.indexed)
        {
          'currency': 'HNL',
          'kind': 'expense',
          'id': 'c$i',
          'name': name,
          'amount': '${(7 - i) * 10000}',
          'count': 1,
        },
    ];
    return Statistics(data);
  }
}

void main() {
  late FakeStatistics repository;
  setUp(() => repository = FakeStatistics());

  Future<void> open(
    WidgetTester tester, {
    FakeStatistics? override,
    FinanceRepository? finance,
    PrivacyController? privacy,
  }) async {
    // Ancho como en las demás pruebas: con la fuente de prueba, un importe de
    // 2^53 no cabe en un teléfono.
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget screen = StatisticsScreen(
      workspace: space,
      finance: finance ?? FakeFinance(),
      repository: override ?? repository,
      clock: () => today,
    );
    if (privacy != null) {
      screen = PrivacyScope(controller: privacy, child: screen);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(body: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Período y filtros'));
    await tester.pumpAndSettle();
  }

  /// Elige una opción del menú abierto.
  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(
      find.ancestor(
        of: find.text(label).last,
        matching: find.byType(CheckedPopupMenuItem<String>),
      ),
    );
    await tester.pumpAndSettle();
  }

  SemanticsNode node(WidgetTester tester, String label) => tester.getSemantics(
    find.ancestor(of: find.text(label), matching: find.byType(MergeSemantics)),
  );

  testWidgets('names the module, then Semana | Mes | Año and the month', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    expect(find.text('Estadísticas'), findsOneWidget);
    for (final tab in ['Semana', 'Mes', 'Año']) {
      expect(find.text(tab), findsOneWidget);
    }
    // El mes en curso, elegido; su nombre a la derecha.
    expect(
      tester.getSemantics(find.text('Mes')).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      tester.getSemantics(find.text('Semana')).flagsCollection.isSelected,
      Tristate.isFalse,
    );
    expect(find.text('Octubre'), findsOneWidget);
    // La pestaña elegida, en tinta.
    final ink = Theme.of(tester.element(find.text('Mes')))
        .colorScheme
        .onSurface;
    final pill = tester.widget<AnimatedContainer>(
      find.ancestor(
        of: find.text('Mes'),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect((pill.decoration! as BoxDecoration).color, ink);
    handle.dispose();
  });

  testWidgets('the previous month comes from the period name and stays «Mes»', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await openMenu(tester);
    await choose(tester, 'Mes anterior');
    expect(find.text('Septiembre'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Mes')).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    // 30 días no tiene pestaña: ninguna queda encendida.
    await openMenu(tester);
    await choose(tester, '30 días');
    expect(find.text('30 días'), findsOneWidget);
    for (final tab in ['Semana', 'Mes', 'Año']) {
      expect(
        tester.getSemantics(find.text(tab)).flagsCollection.isSelected,
        Tristate.isFalse,
        reason: tab,
      );
    }
    handle.dispose();
  });

  group('came in and went out choose what is shown', () {
    testWidgets('expenses by default', (tester) async {
      await open(tester);
      expect(find.text('Entró'), findsOneWidget);
      expect(find.text('Salió'), findsOneWidget);
      expect(find.text('Quedó'), findsOneWidget);
      expect(find.text('Gastos por mes'), findsOneWidget);
      expect(find.text('En qué se fue'), findsOneWidget);
      expect(find.text('Comida'), findsOneWidget);
    });

    testWidgets('income switches the months and the breakdown', (tester) async {
      await open(tester);
      await tester.tap(find.text('Entró'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresos por mes'), findsOneWidget);
      expect(find.text('De dónde vino'), findsOneWidget);
      expect(find.text('Salario'), findsWidgets);
      expect(find.text('Comida'), findsNothing);
    });

    testWidgets('the chosen figure is announced as selected', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(node(tester, 'Salió').flagsCollection.isSelected, Tristate.isTrue);
      expect(
        node(tester, 'Entró').flagsCollection.isSelected,
        Tristate.isFalse,
      );
      handle.dispose();
    });
  });

  group('expenses by month', () {
    testWidgets('six months ending in this one, its figure on top', (
      tester,
    ) async {
      await open(tester, override: _MonthStatistics());
      final labels = ['may', 'jun', 'jul', 'ago', 'sep', 'oct'];
      final xs = <double>[];
      for (final label in labels) {
        final finder = find.textContaining(RegExp('^$label'));
        expect(finder, findsOneWidget, reason: label);
        xs.add(tester.getTopLeft(finder).dx);
      }
      expect(xs, [...xs]..sort());
      // La cifra corta, solo sobre el mes en curso.
      expect(find.text('12.5 mil').hitTestable(), findsOneWidget);
      expect(find.text('20.8 mil').hitTestable(), findsNothing);
      // Agosto fue el mes más alto: su barra es la más alta.
      await tester.tap(find.text('ago'));
      await tester.pumpAndSettle();
      expect(find.text('20.8 mil').hitTestable(), findsOneWidget);
      expect(find.text('12.5 mil').hitTestable(), findsNothing);
    });

    testWidgets('the previous month ends the bars in September', (
      tester,
    ) async {
      await open(tester, override: _MonthStatistics());
      await openMenu(tester);
      await choose(tester, 'Mes anterior');
      expect(find.textContaining(RegExp('^abr')), findsOneWidget);
      expect(find.text('oct'), findsNothing);
    });

    testWidgets('hidden totals hide the figure and the amounts', (
      tester,
    ) async {
      final privacy = PrivacyController()..setHideTotals(true);
      addTearDown(privacy.dispose);
      await open(tester, override: _MonthStatistics(), privacy: privacy);
      expect(find.text('12.5 mil'), findsNothing);
      expect(find.textContaining(RegExp(r'\d\.\d\d')), findsNothing);
      expect(find.text('••••').hitTestable(), findsWidgets);
    });
  });

  group('where it went', () {
    testWidgets('without spending it says so', (tester) async {
      await open(tester, override: _NoSpending());
      expect(find.text('Sin gastos en este período.'), findsOneWidget);
    });

    testWidgets('the largest five, and «Ver todo» shows the rest', (
      tester,
    ) async {
      await open(tester, override: _ManyCategories());
      for (final name in _ManyCategories.names.take(5)) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.text('Ocio'), findsNothing);
      await tester.tap(find.text('Ver todo'));
      await tester.pumpAndSettle();
      expect(find.text('Ocio'), findsOneWidget);
      expect(find.text('Varios'), findsOneWidget);
      await tester.tap(find.text('Ver menos'));
      await tester.pumpAndSettle();
      expect(find.text('Varios'), findsNothing);
    });

    testWidgets('with few categories there is no «Ver todo»', (tester) async {
      await open(tester);
      expect(find.text('Ver todo'), findsNothing);
    });
  });

  group('filters', () {
    testWidgets('one account: no account choice; several: in the menu', (
      tester,
    ) async {
      await open(tester);
      await openMenu(tester);
      expect(find.text('Todas las cuentas'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, finance: MultiFinance());
      await openMenu(tester);
      expect(find.text('Todas las cuentas'), findsOneWidget);
      expect(find.text('Solo bank'), findsNothing);
    });

    testWidgets('the currency only appears with two currencies', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Octubre'), findsOneWidget);
      await openMenu(tester);
      expect(find.text('Moneda'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      repository.two = true;
      await open(tester);
      expect(find.text('Octubre · HNL'), findsOneWidget);
      await openMenu(tester);
      expect(find.text('Moneda'), findsOneWidget);
    });
  });
}
