import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';

import 'package:money_manager/features/statistics/period_bars.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'statistics_ledger.dart';
import 'statistics_test.dart' show space;
import 'widget_test.dart' show FakeFinance;

/// Vista previa de Estadísticas con datos variados. Con
/// `--dart-define=STATISTICS_CAPTURES=<carpeta>` guarda las imágenes para
/// revisarlas; sin él solo comprueba que se dibuja sin errores.
final _today = DateTime(2026, 12, 28, 15);

const _categories = [
  ('home', 'Hogar', 'house', '#8a5a32', 916800, 3),
  ('shop', 'Supermercado', 'shopping-cart', '#6c8e23', 141000, 7),
  ('food', 'Comida rápida', 'pizza', '#d9622b', 64500, 5),
  ('transport', 'Gasolina', 'fuel', '#2f6fb3', 91700, 9),
  ('net', 'Internet y Cable', 'wifi', '#6366f1', 109900, 12),
  ('health', 'Salud', 'heart', '#c2456b', 81400, 14),
  ('leisure', 'Ocio', 'film', '#8a5a9b', 60000, 20),
];

/// Tres años de movimientos: cada mes lo mismo con algún cambio.
List<LedgerEntry> _ledger() => [
  for (
    var month = DateTime(2024, 3);
    month.isBefore(_today);
    month = DateTime(month.year, month.month + 1)
  ) ...[
    earned(DateTime(month.year, month.month, 2), 2800000),
    earned(
      DateTime(month.year, month.month, 15),
      315200,
      category: 'other',
      account: 'cash',
    ),
    for (final (i, (id, _, _, _, amount, day)) in _categories.indexed)
      for (
        var times = 0;
        times < (id == 'food' || id == 'shop' ? 4 : 1);
        times++
      )
        spent(
          DateTime(month.year, month.month, day + times * 5),
          amount + ((month.month * 7 + i * 3) % 5 - 2) * amount ~/ 12,
          category: id,
          account: ['bac', 'bank', 'cash', 'old'][(i + times) % 4],
        ),
  ],
].where((e) => !e.day.isAfter(_today)).toList();

Account _account(
  String id,
  String name,
  String kind,
  String color, {
  bool archived = false,
}) => Account(
  id: id,
  name: name,
  currency: 'HNL',
  balance: BigInt.from(100000),
  included: true,
  archived: archived,
  kind: kind,
  color: color,
);

class _PreviewFinance extends FakeFinance {
  @override
  Future<List<Account>> accounts(String id) async => [
    _account('bac', 'BAC', 'credit', '#8b0000'),
    _account('bank', 'Promerica', 'bank', '#14573a'),
    _account('cash', 'Efectivo', 'cash', '#26302b'),
    _account('old', 'Atlántida', 'bank', '#c4312f', archived: true),
  ];
  @override
  Future<List<Category>> categories(String id) async => [
    for (final (cid, name, icon, color, _, _) in _categories)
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

void main() {
  const canvas = ValueKey('statistics-preview');
  setUpAll(() async {
    final fonts = FontLoader('Gabarito')
      ..addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await fonts.load();
    await icons.load();
    final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
      ..addFont(
        rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
      );
    await lucide.load();
  });

  Future<void> open(
    WidgetTester tester,
    Brightness brightness, {
    double scale = 1,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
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
            extendBody: true,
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
              repository: LedgerStatistics(
                _ledger(),
                names: {
                  for (final (id, name, _, _, _, _) in _categories) id: name,
                  'salary': 'Salario',
                  'other': 'Otros ingresos',
                },
              ),
              onOpenMovements: (_) {},
              clock: () => _today,
            ),
            bottomNavigationBar: PistoNavBar(
              items: const [
                NavItem(label: 'Billetera', glyph: NavGlyph.wallet),
                NavItem(label: 'Movimientos', glyph: NavGlyph.movements),
                NavItem(label: 'Estadísticas', glyph: NavGlyph.statistics),
                NavItem(label: 'Más', glyph: NavGlyph.more),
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
      await open(tester, brightness, size: const Size(390, 1180));
      final name = brightness.name;
      await capture(tester, '$name-month');
      await tester.tap(find.text('Por cuenta'));
      await tester.tap(find.byKey(periodBarKey(DateTime(2026, 11))));
      await tester.pumpAndSettle();
      expect(find.text('BAC'), findsOneWidget);
      await capture(tester, '$name-november-accounts');
      await tester.tap(find.text('Entró'));
      await tester.tap(find.text('Año'));
      await tester.pumpAndSettle();
      await capture(tester, '$name-year-income');
      await tester.tap(find.text('Salió'));
      await tester.tap(find.text('Por categoría'));
      await tester.tap(find.text('Semana'));
      await tester.pumpAndSettle();
      await capture(tester, '$name-week');
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      await capture(tester, '$name-filters');
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 360.0]) {
    testWidgets('everything fits on a phone $width wide', (tester) async {
      await open(tester, Brightness.light, size: Size(width, 1180));
      for (final tab in ['Semana', 'Año', 'Mes']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        await capture(tester, '${width.toInt()}-$tab');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text fits on a narrow phone', (tester) async {
    await open(tester, Brightness.light, scale: 2, size: const Size(360, 2600));
    await capture(tester, 'large');
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Entró'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por cuenta'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
