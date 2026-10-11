import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

/// El campo del importe de la hoja de alta.
Finder get amountField => find.byKey(amountFieldKey);

/// Escribe en el importe carácter a carácter, como lo haría el teclado del
/// dispositivo (cada cambio pasa por el mismo filtro que en la app).
Future<void> typeAmount(WidgetTester tester, String keys) async {
  for (final key in keys.split('')) {
    final field = tester.widget<TextField>(amountField);
    await tester.enterText(amountField, '${field.controller!.text}$key');
    await tester.pump();
  }
}

/// Lo que hay escrito ahora en el importe.
String typedInAmount(WidgetTester tester) =>
    tester.widget<TextField>(amountField).controller!.text;
