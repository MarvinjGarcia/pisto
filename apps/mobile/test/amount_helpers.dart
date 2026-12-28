import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/amount_input.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

/// El campo del importe de la hoja de alta.
Finder get amountField => find.byKey(amountFieldKey);

/// La hoja que se abre encima de Registrar (categorías, cuentas…): Registrar
/// también es una hoja, así que la de arriba es la última.
Finder get topSheet => find.byType(BottomSheet).last;

/// Escribe en el importe carácter a carácter. Al crear, con el teclado de la
/// hoja ([AmountKeypad]); si no está (al corregir, o sin cuentas), como lo haría
/// el teclado del dispositivo. Cada cambio pasa por el mismo filtro que en la app.
Future<void> typeAmount(WidgetTester tester, String keys) async {
  for (final key in keys.split('')) {
    final button = find.byKey(amountKeypadKey(key));
    if (button.evaluate().isNotEmpty) {
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
    } else {
      final field = tester.widget<TextField>(amountField);
      await tester.enterText(amountField, '${field.controller!.text}$key');
    }
    await tester.pump();
  }
}

/// Lo que hay escrito ahora en el importe, sin las comas de miles con que se ve.
String typedInAmount(WidgetTester tester) =>
    ungroupAmount(shownInAmount(tester));

/// El importe tal como se ve («1,250.50»).
String shownInAmount(WidgetTester tester) =>
    tester.widget<TextField>(amountField).controller!.text;

/// Abre el menú de la fecha y elige.
Future<void> pickDay(WidgetTester tester, String day) async {
  await tester.tap(find.byKey(movementDateKey));
  await tester.pumpAndSettle();
  await tester.tap(
    find.ancestor(
      of: find.text(day),
      matching: find.byWidgetPredicate((widget) => widget is PopupMenuItem),
    ),
  );
  await tester.pumpAndSettle();
}

/// Llena la hoja de alta (importe y categoría) para dejarla lista para guardar.
Future<void> fillMovement(WidgetTester tester, {String amount = '5'}) async {
  await typeAmount(tester, amount);
  final food = find.byKey(const ValueKey('movement-category-food'));
  await tester.ensureVisible(food);
  await tester.tap(food);
  await tester.pumpAndSettle();
}
