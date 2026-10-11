import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/charts/daily_bars.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/home/home_spending.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

import 'home_test.dart' show HomeFinance, account, owner;
import 'movements_test.dart' show record;
import 'quick_add_test.dart' show ScriptedMovements;
import 'statistics_test.dart' show FakeStatistics, reportJson;

const _categories = [
  ('food', 'Comida', 'utensils', '#EA580C', 450000),
  ('home', 'Hogar', 'house', '#A16207', 350000),
  ('transport', 'Transporte', 'car', '#2563EB', 220000),
  ('health', 'Salud', 'heart', '#BE123C', 130000),
  ('leisure', 'Ocio', 'film', '#7C3AED', 75000),
  ('coffee', 'Café', 'coffee', '#92400E', 40000),
];

class PreviewFinance extends HomeFinance {
  PreviewFinance()
    : super([
        account('cash', 'Efectivo', 'HNL', 120000),
        account('bank', 'Cuenta de ahorro', 'HNL', 1800000),
        account('usd', 'Dólares', 'USD', 25000),
      ]);
  @override
  Future<List<Category>> categories(String id) async => [
    for (final (id, name, icon, color, _) in _categories)
      Category(
        id: id,
        name: name,
        kind: 'expense',
        color: color,
        icon: icon,
        archived: false,
      ),
  ];
}

class PreviewStatistics extends FakeStatistics {
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    final data = reportJson(filters);
    data['totals'] = [
      {
        'currency': 'HNL',
        'income': '3500000',
        'expense': '1265000',
        'net': '2235000',
        'count': 45,
      },
    ];
    data['categories'] = [
      for (final (id, name, _, _, amount) in _categories)
        {
          'currency': 'HNL',
          'kind': 'expense',
          'id': id,
          'name': name,
          'amount': '$amount',
          'count': 5,
        },
    ];
    if (data['previous'] != null) {
      (data['previous'] as Map<String, dynamic>)['totals'] = [
        {
          'currency': 'HNL',
          'income': '3200000',
          'expense': '1400000',
          'net': '1800000',
          'count': 40,
        },
      ];
    }
    final from = DateTime.parse(filters['from']!);
    data['series'] = [
      for (var i = 0; i < 30; i++)
        {
          'period': from
              .add(Duration(days: i))
              .toIso8601String()
              .substring(0, 10),
          'currency': 'HNL',
          'income': '0',
          'expense': '${(i % 5 + 1) * 14000}',
          'net': '-${(i % 5 + 1) * 14000}',
        },
    ];
    return Statistics(data);
  }
}

void main() {
  const canvas = ValueKey('home-preview');
  late PreviewStatistics statistics;
  late PrivacyController privacy;
  setUp(() {
    statistics = PreviewStatistics();
    privacy = PrivacyController(MemoryUsageStore());
  });
  setUpAll(() async {
    final fonts = FontLoader('Figtree')
      ..addFont(rootBundle.load('assets/fonts/Figtree-Regular.ttf'));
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
          builder: (context, child) => PrivacyScope(
            controller: privacy,
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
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
            body: HomeScreen(
              workspace: owner,
              finance: PreviewFinance(),
              statistics: statistics,
              movements: ScriptedMovements([
                record(),
                record()..['note'] = 'Café de la tarde',
              ]),
              greeting: 'Marvin',
              clock: () => DateTime(2026, 10, 11),
              onOpenAccounts: () {},
              onOpenMovements: () {},
              onOpenPreset: (_) {},
            ),
            floatingActionButton: FloatingActionButton(
              onPressed: () {},
              child: const Icon(Icons.add),
            ),
            floatingActionButtonLocation: const LoweredCenterDocked(),
            bottomNavigationBar: PistoNavBar(
              items: const [
                NavItem(
                  label: 'Inicio',
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home,
                ),
                NavItem(
                  label: 'Movimientos',
                  icon: Icons.swap_vert,
                  selectedIcon: Icons.swap_vert,
                ),
                NavItem(
                  label: 'Estadísticas',
                  icon: Icons.bar_chart,
                  selectedIcon: Icons.bar_chart,
                ),
                NavItem(
                  label: 'Más',
                  icon: Icons.more_horiz,
                  selectedIcon: Icons.more_horiz,
                ),
              ],
              index: 0,
              gap: true,
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    const directory = String.fromEnvironment('HOME_CAPTURES');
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

  Future<void> analysis(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byType(HomeSpending),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('home-spending')));
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'home hierarchy and one analysis at a time in ${brightness.name}',
      (tester) async {
        await open(tester, brightness);
        await capture(tester, '${brightness.name}-overview');
        await analysis(tester);
        expect(find.text('Comida'), findsWidgets);
        expect(find.byType(DailyBars), findsNothing);
        await capture(tester, '${brightness.name}-categories');
        final count = statistics.requests.length;
        await tester.tap(find.text('Por día'));
        await tester.pumpAndSettle();
        expect(find.byType(DailyBars), findsOneWidget);
        expect(statistics.requests.length, count);
        expect(find.text('Últimos 30 días'), findsOneWidget);
        await capture(tester, '${brightness.name}-daily');
        await tester.tap(find.text('Por categoría'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Ver 1 categoría más'));
        await tester.tap(find.text('Ver 1 categoría más'));
        await tester.pumpAndSettle();
        expect(find.text('Café'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('hidden amounts stay masked when changing analysis', (
    tester,
  ) async {
    await open(tester, Brightness.light);
    await tester.tap(find.byTooltip('Ocultar saldos'));
    await tester.pumpAndSettle();
    await analysis(tester);
    expect(find.text('L 4,500.00'), findsNothing);
    expect(find.text('••••'), findsWidgets);
    await tester.tap(find.text('Por día'));
    await tester.pumpAndSettle();
    expect(find.text('•••• en gastos'), findsOneWidget);
  });

  testWidgets('large text fits on a narrow phone in both analyses', (
    tester,
  ) async {
    await open(tester, Brightness.light, scale: 2);
    expect(tester.takeException(), isNull);
    await analysis(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Por día'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
