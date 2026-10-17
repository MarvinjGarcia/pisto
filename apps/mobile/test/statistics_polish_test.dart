import 'dart:ui' show Tristate;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'statistics_test.dart'
    show FakeStatistics, MultiFinance, reportJson, space, today;
import 'widget_test.dart' show FakeFinance;

/// Una serie mensual de enero a octubre en la que los tres primeros meses no
/// tienen movimientos.
class _YearStatistics extends FakeStatistics {
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final data = reportJson(filters);
    if (filters['granularity'] == 'month') {
      data['series'] = [
        for (var month = 1; month <= 10; month++)
          {
            'period': '2026-${month.toString().padLeft(2, '0')}-01',
            'currency': 'HNL',
            'income': month <= 3 ? '0' : '300000',
            'expense': month <= 3 ? '0' : '${month * 10000}',
            'net': '0',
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
    data['series'] = [
      for (var i = 0; i < 3; i++)
        {
          'period': '2026-09-${11 + i}',
          'currency': 'HNL',
          'income': '50000',
          'expense': '0',
          'net': '50000',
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
  }) async {
    // Ancho como en las demás pruebas: con la fuente de prueba, un importe de
    // 2^53 no cabe en un teléfono.
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(
          body: StatisticsScreen(
            workspace: space,
            finance: finance ?? FakeFinance(),
            repository: override ?? repository,
            clock: () => today,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  BarChartData chart(WidgetTester tester) =>
      tester.widget<BarChart>(find.byType(BarChart)).data;

  testWidgets('has no big title: the periods come first', (tester) async {
    await open(tester);
    expect(find.text('Estadísticas'), findsNothing);
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '30 días'),
    );
    expect(chip.showCheckmark, isFalse);
    expect(chip.selected, isTrue);
  });

  group('the three figures choose what is shown', () {
    testWidgets('expenses by default: one series, its breakdown', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Gastos · 30 días'), findsOneWidget);
      expect(find.text('Gasto por día'), findsOneWidget);
      expect(find.text('Gastos por categoría'), findsOneWidget);
      expect(find.byType(SegmentedButton<String>), findsNothing);
      expect(
        chart(tester).barGroups.every((group) => group.barRods.length == 1),
        isTrue,
      );
    });

    testWidgets('income switches the caption, the chart and the breakdown', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Ingresos'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresos · 30 días'), findsOneWidget);
      expect(find.text('Ingreso por día'), findsOneWidget);
      expect(find.text('Ingresos por categoría'), findsOneWidget);
      expect(find.text('Salario'), findsWidgets);
      expect(
        chart(tester).barGroups.every((group) => group.barRods.length == 1),
        isTrue,
      );
    });

    testWidgets('net shows both series and asks which breakdown', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Neto'));
      await tester.pumpAndSettle();
      expect(find.text('Neto · 30 días'), findsOneWidget);
      expect(find.text('Ingresos y gastos'), findsOneWidget);
      expect(find.text('Por categoría'), findsOneWidget);
      expect(
        chart(tester).barGroups.every((group) => group.barRods.length == 2),
        isTrue,
      );
      expect(find.byType(SegmentedButton<String>), findsOneWidget);
      expect(find.text('Salario'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedButton<String>),
          matching: find.text('Ingresos'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Salario'), findsWidgets);
    });

    testWidgets('the chosen figure is announced as selected', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      SemanticsNode node(String label) => tester.getSemantics(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(MergeSemantics),
        ),
      );
      expect(node('Gastos').flagsCollection.isSelected, Tristate.isTrue);
      expect(node('Ingresos').flagsCollection.isSelected, Tristate.isFalse);
      handle.dispose();
    });
  });

  group('the chart', () {
    testWidgets('draws the average as a dashed line (not for the net)', (
      tester,
    ) async {
      await open(tester);
      expect(chart(tester).extraLinesData.horizontalLines, hasLength(1));
      await tester.tap(find.text('Neto'));
      await tester.pumpAndSettle();
      expect(chart(tester).extraLinesData.horizontalLines, isEmpty);
    });

    testWidgets('says the average and the highest period instead of a hint', (
      tester,
    ) async {
      await open(tester);
      expect(find.textContaining('Toca una barra'), findsNothing);
      // 1,250 / 3 tramos = 4.16: el promedio de gastos; el más alto, el segundo.
      expect(find.textContaining('Promedio L 4.16 por día'), findsOneWidget);
      expect(find.textContaining('Más alto:'), findsOneWidget);
      expect(find.textContaining('L 12.50'), findsWidgets);
    });

    testWidgets('without spending it says so', (tester) async {
      await open(tester, override: _NoSpending());
      expect(find.text('Sin gastos en este período.'), findsWidgets);
      expect(find.textContaining('Más alto:'), findsNothing);
    });

    testWidgets('the net reads the average of both series', (tester) async {
      await open(tester);
      await tester.tap(find.text('Neto'));
      await tester.pumpAndSettle();
      expect(find.text('Promedio por día'), findsOneWidget);
      expect(find.textContaining('Ingresos L'), findsWidgets);
    });

    testWidgets('the yearly chart starts at the first month with data', (
      tester,
    ) async {
      await open(tester, override: _YearStatistics());
      await tester.ensureVisible(find.text('Este año'));
      await tester.tap(find.text('Este año'));
      await tester.pumpAndSettle();
      // Abril a octubre: los tres meses vacíos del principio no se dibujan.
      expect(chart(tester).barGroups, hasLength(7));
    });
  });

  group('filters', () {
    testWidgets('one account: no account button; several: a round button', (
      tester,
    ) async {
      await open(tester);
      expect(find.byTooltip('Filtrar por cuenta'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, finance: MultiFinance());
      expect(find.byTooltip('Filtrar por cuenta'), findsOneWidget);
      expect(find.text('Cuenta: Todas'), findsNothing);
    });

    testWidgets('the currency menu only appears with two currencies', (
      tester,
    ) async {
      await open(tester);
      expect(find.byTooltip('Cambiar moneda'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      repository.two = true;
      await open(tester);
      expect(find.byTooltip('Cambiar moneda'), findsOneWidget);
    });
  });
}
