import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/movements/movement_filters.dart';

/// Elige un tipo en la fila de filtros de Movimientos (`null` = todos). Avanza a
/// mano: con una carga en marcha la pantalla no se queda quieta.
Future<void> chooseKind(WidgetTester tester, String? kind) async {
  // Lo que tarda en irse la hoja anterior, si la hubo.
  await tester.pump(const Duration(milliseconds: 400));
  final pill = find.byKey(movementFilterKey('tipo'));
  // Solo si hace falta: también movería la lista.
  if (pill.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(pill);
    await tester.pump();
  }
  await tester.tap(pill);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.byKey(movementKindKey(kind)));
  await tester.pump();
}

/// Lo que dice un filtro en su botón.
String filterLabel(WidgetTester tester, String name) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(movementFilterKey(name)),
        matching: find.byType(Text),
      ),
    )
    .data!;

/// Abre el campo de búsqueda, si no lo está.
Future<void> openSearch(WidgetTester tester) async {
  if (find.byType(TextField).evaluate().isNotEmpty) return;
  await tester.tap(find.byKey(movementSearchKey));
  await tester.pumpAndSettle();
}
