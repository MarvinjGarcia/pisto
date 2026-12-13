import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'statistics_test.dart'
    show FakeStatistics, MultiFinance, reportJson, space, today;

/// Vista previa de Estadísticas con datos variados. Con
/// `--dart-define=STATISTICS_CAPTURES=<carpeta>` guarda las imágenes para
/// revisarlas; sin él solo comprueba que se dibuja sin errores.
const _categories = [
  ('home', 'Hogar', 'house', '#8a5a32', 916800),
  ('shop', 'Compras', 'shopping-bag', '#6366f1', 281200),
  ('food', 'Alimentación', 'utensils', '#d9622b', 195700),
  ('transport', 'Transporte', 'car', '#2f6fb3', 118200),
  ('health', 'Salud', 'heart', '#c2456b', 81400),
  ('leisure', 'Ocio', 'film', '#8a5a9b', 60000),
  ('misc', 'Varios', 'receipt', '#6b6b6b', 52700),
];

class _PreviewFinance extends MultiFinance {
  @override
  Future<List<Category>> categories(String id) async => [
    for (final (cid, name, icon, color, _) in _categories)
      Category(
        id: cid,
        name: name,
        kind: 'expense',
        color: color,
        icon: icon,
        archived: false,
      ),
  ];
}

class _PreviewStatistics extends FakeStatistics {
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final data = reportJson(filters);
    // «Gastos por mes»: seis meses que terminan en el del periodo.
    if (!filters.containsKey('compare')) {
      final to = DateTime.parse(filters['to']!);
      const spent = [1560000, 1920000, 1400000, 2080000, 1760000, 1250500];
      data['series'] = [
        for (var i = 0; i < spent.length; i++)
          {
            'period':
                '${DateTime(to.year, to.month - 5 + i).toIso8601String().substring(0, 7)}-01',
            'currency': 'HNL',
            'income': '3115200',
            'expense': '${spent[i]}',
            'net': '${3115200 - spent[i]}',
          },
      ];
      return Statistics(data);
    }
    final from = DateTime.parse(filters['from']!);
    String day(int i) =>
        from.add(Duration(days: i)).toIso8601String().substring(0, 10);
    const spend = [
      0,
      31200,
      0,
      18200,
      29000,
      0,
      116800,
      0,
      0,
      81400,
      31300,
      0,
      14200,
      52700,
      0,
      0,
      60000,
      19570,
      0,
      24800,
      0,
      88000,
      0,
      35000,
      0,
      41000,
      0,
      250000,
      0,
      20000,
    ];
    final expenses = [for (var i = 0; i < 30; i++) spend[i]];
    final sum = expenses.fold<int>(0, (a, b) => a + b);
    data['series'] = [
      for (var i = 0; i < 30; i++)
        {
          'period': day(i),
          'currency': 'HNL',
          'income': i == 14 ? '315200' : (i == 1 ? '2800000' : '0'),
          'expense': '${expenses[i]}',
          'net': '${(i == 14 ? 315200 : (i == 1 ? 2800000 : 0)) - expenses[i]}',
        },
    ];
    data['totals'] = [
      {
        'currency': 'HNL',
        'income': '3115200',
        'expense': '$sum',
        'net': '${3115200 - sum}',
        'count': 40,
      },
    ];
    // Los gastos por categoría suman lo mismo que los de la serie.
    final catSum = _categories.fold<int>(0, (a, c) => a + c.$5);
    int scaled(int amount) => (amount * sum / catSum).round();
    data['categories'] = [
      for (final (id, name, _, _, amount) in _categories)
        {
          'currency': 'HNL',
          'kind': 'expense',
          'id': id,
          'name': name,
          'amount': '${scaled(amount)}',
          'count': 4,
        },
      {
        'currency': 'HNL',
        'kind': 'income',
        'id': 'salary',
        'name': 'Salario',
        'amount': '2800000',
        'count': 1,
      },
    ];
    if (data['previous'] != null) {
      (data['previous'] as Map<String, dynamic>)['totals'] = [
        {
          'currency': 'HNL',
          'income': '2800000',
          'expense': '${(sum * .97).round()}',
          'net': '${2800000 - (sum * .97).round()}',
          'count': 38,
        },
      ];
      (data['previous'] as Map<String, dynamic>)['categories'] = [
        for (final (id, name, _, _, amount) in _categories)
          {
            'currency': 'HNL',
            'kind': 'expense',
            'id': id,
            'name': name,
            'amount': '${(scaled(amount) * .95).round()}',
            'count': 4,
          },
      ];
    }
    return Statistics(data);
  }
}

void main() {
  const canvas = ValueKey('statistics-preview');
  setUpAll(() async {
    final fonts = FontLoader('Gabarito')
      ..addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await fonts.load();
    await icons.load();
  });

  Future<void> open(
    WidgetTester tester,
    Brightness brightness, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: canvas,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: pistoTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            appBar: AppBar(
              title: const Text('Pisto'),
              actions: const [
                Padding(
                  padding: EdgeInsets.only(right: 20),
                  child: CircleAvatar(radius: 16, child: Text('M')),
                ),
              ],
            ),
            body: StatisticsScreen(
              workspace: space,
              finance: _PreviewFinance(),
              repository: _PreviewStatistics(),
              clock: () => today,
            ),
            bottomNavigationBar: PistoNavBar(
              items: const [
                NavItem(
                  label: 'Billetera',
                  icon: LucideIcons.house,
                  selectedIcon: LucideIcons.house,
                ),
                NavItem(
                  label: 'Movimientos',
                  icon: LucideIcons.arrowLeftRight,
                  selectedIcon: LucideIcons.arrowLeftRight,
                ),
                NavItem(
                  label: 'Estadísticas',
                  icon: LucideIcons.chartColumn,
                  selectedIcon: LucideIcons.chartColumn,
                ),
                NavItem(
                  label: 'Más',
                  icon: LucideIcons.layoutGrid,
                  selectedIcon: LucideIcons.layoutGrid,
                ),
              ],
              index: 2,
              onCreate: () {},
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    const directory = String.fromEnvironment('STATISTICS_CAPTURES');
    if (directory.isEmpty) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(canvas),
      );
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File('$directory/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('statistics in ${brightness.name}', (tester) async {
      await open(tester, brightness);
      await capture(tester, '${brightness.name}-expense');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -620));
      await tester.pumpAndSettle();
      await capture(tester, '${brightness.name}-expense-categories');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 1500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entró'));
      await tester.pumpAndSettle();
      await capture(tester, '${brightness.name}-income');
      await tester.tap(find.text('Año'));
      await tester.pumpAndSettle();
      await capture(tester, '${brightness.name}-year');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text fits on a narrow phone', (tester) async {
    await open(tester, Brightness.light, scale: 2);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Entró'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
