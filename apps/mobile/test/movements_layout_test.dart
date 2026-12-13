import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'movements_test.dart' show FakeMovements, record;
import 'widget_test.dart' show FakeFinance;

/// Vista previa de Movimientos con datos variados. Con
/// `--dart-define=MOVEMENTS_CAPTURES=<carpeta>` guarda las imágenes para
/// revisarlas; sin él solo comprueba que se dibuja sin errores.
Map<String, dynamic> _movement(
  String id,
  String note,
  String category,
  int minor,
  String account,
  int daysAgo, {
  String kind = 'expense',
}) {
  final now = DateTime.now();
  final at = DateTime(now.year, now.month, now.day - daysAgo, 12).toUtc();
  return record(kind: kind)
    ..['id'] = id
    ..['note'] = note
    ..['category_id'] = category.toLowerCase()
    ..['category_name'] = category
    ..['occurred_at'] = at.toIso8601String()
    ..['entries'] = [
      {
        'account_id': account.toLowerCase(),
        'account_name': account,
        'currency': 'HNL',
        'amount_minor': '${kind == 'income' ? minor : -minor}',
      },
    ];
}

class _PreviewMovements extends FakeMovements {
  final _items = [
    _movement('1', 'Streaming', 'Suscripciones', 14200, 'Tarjeta Visa', 1),
    _movement(
      '2',
      'Proyecto web',
      'Freelance',
      315200,
      'Banco Atlántida',
      3,
      kind: 'income',
    ),
    _movement('3', 'Taxi', 'Transporte', 18200, 'Efectivo', 3),
    _movement('4', 'Estacionamiento', 'Transporte', 29000, 'Efectivo', 3),
    _movement('5', 'Energía e internet', 'Hogar', 116800, 'Banco Atlántida', 5),
    _movement('6', 'Farmacia', 'Salud', 81400, 'Tarjeta Visa', 8),
    _movement('7', 'Pulpería', 'Alimentación', 31300, 'Tarjeta Visa', 9),
  ];
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    return MovementPage({
      'items': _items,
      'total': _items.length,
      'summary': [
        {
          'currency': 'HNL',
          'income_minor': '17988500',
          'expense_minor': '9960500',
        },
      ],
    });
  }
}

void main() {
  const canvas = ValueKey('movements-preview');
  const owner = Workspace(
    id: 'ws',
    name: 'Personal',
    currency: 'HNL',
    role: 'owner',
  );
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
            body: MovementsScreen(
              workspace: owner,
              finance: FakeFinance(),
              repository: _PreviewMovements(),
              showCreateButton: false,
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
              index: 1,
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
    const directory = String.fromEnvironment('MOVEMENTS_CAPTURES');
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
    testWidgets('movements list, detail and filters in ${brightness.name}', (
      tester,
    ) async {
      await open(tester, brightness);
      await capture(tester, '${brightness.name}-list');
      await Scrollable.ensureVisible(
        tester.element(find.text('Taxi')),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Taxi'));
      await tester.pumpAndSettle();
      await capture(tester, '${brightness.name}-detail');
      await tester.tapAt(const Offset(10, 60));
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.byTooltip('Filtros')),
        alignment: .5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Este mes'));
      await tester.pumpAndSettle();
      await capture(tester, '${brightness.name}-filters');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text fits on a narrow phone', (tester) async {
    await open(tester, Brightness.light, scale: 2);
    expect(tester.takeException(), isNull);
    // Con texto al 200 % el encabezado (título, búsqueda, chips, totales)
    // llena la pantalla: se baja hasta la primera fila, como haría la persona.
    await tester.scrollUntilVisible(
      find.text('Taxi'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Taxi')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Taxi'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(10, 60));
    await tester.pumpAndSettle();
    // Los filtros están arriba del todo: se vuelve a subir.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filtros'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
