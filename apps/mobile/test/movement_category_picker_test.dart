import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_dot.dart';
import 'package:money_manager/features/movements/movement_category_picker.dart';

void main() {
  final categories = [
    for (var i = 0; i < 40; i++)
      Category(
        id: 'health$i',
        name: 'Clínica $i',
        kind: 'expense',
        color: '#ef4444',
        icon: 'stethoscope',
        archived: false,
      ),
    for (var i = 0; i < 40; i++)
      Category(
        id: 'travel$i',
        name: 'Transporte $i',
        kind: 'expense',
        color: '#3b82f6',
        icon: 'bus',
        archived: false,
      ),
    const Category(
      id: 'custom',
      name: 'Mi categoría personal con un nombre muy largo',
      kind: 'expense',
      color: null,
      icon: null,
      archived: false,
    ),
  ];

  Future<void> open(
    WidgetTester tester, {
    ValueChanged<String>? onSelected,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: MovementCategoryPicker(
                categories: categories,
                frequentIds: const {'health0'},
                selected: 'health0',
                onSelected: onSelected ?? (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'many categories stay in closed groups; frequent icons are large and unique',
    (tester) async {
      await open(tester);
      expect(find.text('Clínica 0'), findsOneWidget);
      expect(find.text('Clínica 39'), findsNothing);
      expect(find.text('Transporte 39'), findsNothing);
      expect(tester.widget<CategoryDot>(find.byType(CategoryDot)).size, 56);
      await tester.tap(find.text('Salud y bienestar'));
      await tester.pumpAndSettle();
      expect(find.text('Clínica 0'), findsOneWidget);
      expect(find.text('Clínica 39'), findsOneWidget);
      await tester.tap(find.text('Transporte'));
      await tester.pumpAndSettle();
      expect(find.text('Clínica 39'), findsNothing);
      expect(find.text('Transporte 39'), findsOneWidget);
    },
  );

  testWidgets('search finds a category in a closed group without accents', (
    tester,
  ) async {
    String? selected;
    await open(tester, onSelected: (id) => selected = id);
    await tester.enterText(find.byType(TextField), 'clinica 39');
    await tester.pumpAndSettle();
    expect(find.text('Clínica 39'), findsOneWidget);
    expect(find.text('Clínica 0'), findsNothing);
    await tester.tap(find.text('Clínica 39'));
    await tester.pump();
    expect(selected, 'health39');
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    expect(find.text('No hay categorías para esa búsqueda.'), findsOneWidget);
  });

  testWidgets('custom names remain readable with large text', (tester) async {
    await open(tester, scale: 2);
    await tester.enterText(find.byType(TextField), 'mi categoria');
    await tester.pumpAndSettle();
    expect(find.text(categories.last.name), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
