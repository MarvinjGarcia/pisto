import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/core/brand/pisto_logo.dart' show parseBrandPath;
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_dot.dart';
import 'package:money_manager/features/categories/category_icons.dart';
import 'package:money_manager/features/categories/category_presentation.dart';
import 'package:money_manager/features/merchants/merchant.dart';
import 'package:money_manager/features/merchants/merchants.g.dart';
import 'package:money_manager/features/merchants/merchant_dot.dart';
import 'package:money_manager/features/merchants/note_dot.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_row.dart';

void main() {
  const food = Category(
    id: 'food',
    name: 'Comida',
    kind: 'expense',
    color: '#d9622b',
    icon: 'utensils',
    archived: false,
  );

  Future<void> pumpRow(
    WidgetTester tester,
    String note, {
    String kind = 'expense',
    Brightness brightness = Brightness.light,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: MovementRow(
          movement: Movement({
            'id': 'm1',
            'kind': kind,
            'category_id': kind == 'transfer' ? null : 'food',
            'category_name': kind == 'transfer' ? null : 'Comida',
            'occurred_at': '2026-12-01T12:00:00Z',
            'note': note,
            'deleted_at': null,
            'entries': [
              {
                'account_id': 'a',
                'account_name': 'Efectivo',
                'currency': 'HNL',
                'amount_minor': '-1250',
              },
            ],
          }),
          category: kind == 'transfer' ? null : food,
          onTap: () {},
        ),
      ),
    ),
  );

  test('recognises the same notes as the web', () {
    final file = File('../../design/merchants/cases.json');
    final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final cases = data['cases'] as Map<String, dynamic>;
    expect(cases.length, greaterThan(20));
    for (final MapEntry(key: note, value: id) in cases.entries) {
      expect(merchantOf(note)?.id, id, reason: '«$note»');
    }
  });

  test(
    'each has a drawable logo inside its box, or an icon of the catalog',
    () {
      for (final merchant in [...merchants, ...commonThings]) {
        final logo = merchant.logo;
        expect(logo == null, merchant.icon != null, reason: merchant.id);
        if (logo == null) {
          expect(categoryIconIndex, contains(merchant.icon));
          continue;
        }
        final bounds = parseBrandPath(logo.path).getBounds();
        expect(bounds.center.dx, closeTo(50, 1), reason: merchant.id);
        expect(bounds.center.dy, closeTo(50, 1), reason: merchant.id);
        expect(
          bounds.longestSide,
          inInclusiveRange(40, 74),
          reason: merchant.id,
        );
      }
    },
  );

  testWidgets('a movement shows the logo of its merchant, light and dark', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      await pumpRow(tester, 'Netflix', brightness: brightness);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MerchantDot>(find.byType(MerchantDot)).logo,
        merchants.firstWhere((m) => m.id == 'netflix').logo,
      );
      expect(find.byType(CategoryDot), findsNothing);
      // La categoría se sigue leyendo.
      expect(find.textContaining('Comida'), findsOneWidget);
    }
  });

  testWidgets('without a logo it takes a closer icon, else its category', (
    tester,
  ) async {
    await pumpRow(tester, "Wendy's");
    expect(find.byIcon(LucideIcons.hamburger), findsOneWidget);
    await pumpRow(tester, 'Almuerzo');
    expect(find.byIcon(LucideIcons.utensils), findsOneWidget);
  });

  testWidgets('a category called like a merchant carries its logo', (
    tester,
  ) async {
    Category named(String name, [String? icon = 'tag']) => Category(
      id: name,
      name: name,
      kind: 'expense',
      color: '#e9b90b',
      icon: icon,
      archived: false,
    );
    Future<void> pump(Widget child) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );
    MerchantLogo? shown() => tester
        .widgetList<MerchantDot>(find.byType(MerchantDot))
        .firstOrNull
        ?.logo;
    final amazon = merchants.firstWhere((m) => m.id == 'amazon').logo;

    await pump(CategoryDot(category: named('Amazon')));
    expect(shown(), amazon);
    // También sus movimientos, tengan o no nota.
    final drawn = presentedCategory(
      category: named('Amazon', null),
      name: 'Amazon',
      kind: 'expense',
    );
    for (final note in ['', 'Silla plegable']) {
      await pump(NoteDot(note: note, category: drawn));
      expect(shown(), amazon, reason: '«$note»');
    }
    // El icono que eligió la persona manda, y un nombre corriente no lleva logo.
    await pump(CategoryDot(category: named('Amazon', 'gift')));
    expect(find.byIcon(LucideIcons.gift), findsOneWidget);
    await pump(CategoryDot(category: named('Viajes')));
    expect(shown(), isNull);
    expect(find.text('V'), findsOneWidget);
  });

  testWidgets('a transfer keeps its symbol whatever its note says', (
    tester,
  ) async {
    await pumpRow(tester, 'Netflix', kind: 'transfer');
    expect(find.byType(MerchantDot), findsNothing);
    expect(find.byIcon(LucideIcons.arrowLeftRight), findsOneWidget);
  });
}
