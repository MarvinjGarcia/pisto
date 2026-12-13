import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/home/home_wallet.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
        account('cash', 'Efectivo', 'HNL', 120000, kind: 'cash'),
        account('bank', 'Cuenta de ahorro', 'HNL', 1800000, kind: 'bank'),
        account('usd', 'Dólares', 'USD', 25000, kind: 'bank'),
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
    // Un pago grande el día 3 (la renta) y gasto menudo el resto; el mes
    // anterior fue un cuarto más caro, para que la comparación diga algo.
    final previous = from.month == 9;
    int expense(int i) {
      final small = (i % 5 + 1) * 14000;
      return (i == 2 ? 800000 : 0) + (previous ? small * 5 ~/ 4 : small);
    }

    data['series'] = [
      for (var i = 0; i < 30; i++)
        {
          'period': from
              .add(Duration(days: i))
              .toIso8601String()
              .substring(0, 10),
          'currency': 'HNL',
          'income': '0',
          'expense': '${expense(i)}',
          'net': '-${expense(i)}',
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
              clock: () => DateTime(2026, 10, 11),
              onOpenAccounts: () {},
              onOpenMovements: () {},
              onOpenStatistics: () {},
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
              index: 0,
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

  Future<void> bottom(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'home is a balance, the wallet and the latest movements in ${brightness.name}',
      (tester) async {
        await open(tester, brightness);
        await capture(tester, '${brightness.name}-overview');
        expect(find.text('Tienes en total'), findsOneWidget);
        expect(find.textContaining('Te quedan'), findsOneWidget);
        expect(find.byKey(homeWalletFrontKey('bank')), findsOneWidget);
        expect(find.text('Movimientos · Cuenta de ahorro'), findsOneWidget);
        // Lo que ya no está: el mes con su gráfica vive en Estadísticas; las
        // categorías y la lista de cuentas, en Estadísticas y Cuentas.
        expect(find.text('Tu mes de un vistazo'), findsNothing);
        expect(find.text('Tus gastos'), findsNothing);
        expect(find.text('Cuentas'), findsNothing);
        await bottom(tester);
        await capture(tester, '${brightness.name}-movements');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('hidden amounts stay masked', (tester) async {
    await open(tester, Brightness.light);
    // El ojo está en la barra del armazón; aquí se usa su controlador.
    privacy.setHideTotals(true);
    await tester.pumpAndSettle();
    // Ningún importe con decimales a la vista: solo «••••».
    expect(find.textContaining(RegExp(r'\d[\d,]*\.\d\d')), findsNothing);
    expect(find.text('••••'), findsWidgets);
    expect(find.textContaining('Te quedan'), findsNothing);
  });

  testWidgets('large text fits on a narrow phone', (tester) async {
    await open(tester, Brightness.light, scale: 2);
    expect(tester.takeException(), isNull);
    await bottom(tester);
    expect(tester.takeException(), isNull);
  });
}
