import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

import 'amount_helpers.dart';
import 'movements_test.dart' show FakeMovements, record, space;
import 'quick_add_test.dart' show QuickFinance;

/// Al crear, el importe se escribe con el teclado de la hoja ([AmountKeypad])
/// sobre un campo de texto de verdad que no abre el del sistema (uno físico
/// sigue funcionando y pasa por el mismo filtro). Al corregir, el campo usa el
/// teclado numérico del dispositivo.
void main() {
  late FakeMovements repository;

  Future<void> open(WidgetTester tester, {Movement? movement}) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showQuickAdd(
                context,
                workspace: space,
                finance: QuickFinance(),
                repository: repository,
                usage: MemoryUsageStore(),
                movement: movement,
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  bool focused(WidgetTester tester) =>
      tester.widget<TextField>(amountField).focusNode!.hasFocus;

  setUp(() => repository = FakeMovements());

  testWidgets('creating, the amount takes the sheet keypad, ready to type', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    final field = tester.widget<TextField>(amountField);
    // El teclado del sistema no se abre: el de la hoja ya está a la vista.
    expect(field.keyboardType, TextInputType.none);
    expect(field.enabled, isTrue);
    expect(focused(tester), isTrue, reason: 'el cursor ya está en el importe');
    expect(find.byType(AmountKeypad), findsOneWidget);
    for (final key in [
      for (var digit = 0; digit <= 9; digit++) '$digit',
      '.',
      amountKeypadDelete,
    ]) {
      expect(find.byKey(amountKeypadKey(key)), findsOneWidget, reason: key);
    }
    expect(find.byIcon(LucideIcons.delete), findsOneWidget);
    expect(find.bySemanticsLabel('Borrar'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('correcting, the device numeric keyboard is used instead', (
    tester,
  ) async {
    await open(tester, movement: Movement(record()));
    final field = tester.widget<TextField>(amountField);
    expect(
      field.keyboardType,
      const TextInputType.numberWithOptions(decimal: true),
    );
    expect(find.byType(AmountKeypad), findsNothing);
    expect(typedInAmount(tester), '12.50');
  });

  testWidgets(
    'a comma from a physical keyboard is a decimal point, stored with a point',
    (tester) async {
      await open(tester);
      await typeAmount(tester, '12,5');
      expect(typedInAmount(tester), '12.5');
      await tester.tap(find.text('Comida'));
      await tester.pump();
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['amountMinor'], '1250');
    },
  );

  testWidgets(
    'only an amount can be written, and a pasted one with separators is understood',
    (tester) async {
      await open(tester);
      await tester.enterText(amountField, 'abc');
      await tester.pump();
      expect(typedInAmount(tester), '');
      await tester.enterText(amountField, '1,250.50');
      await tester.pump();
      expect(typedInAmount(tester), '1250.50');
      expect(find.text('HNL 1,250.50 · hoy'), findsOneWidget);
      // Más de dos decimales, de nueve cifras o ambiguo: no se recorta ni se adivina, se rechaza.
      await tester.enterText(amountField, '12.345');
      await tester.pump();
      expect(typedInAmount(tester), '1250.50');
      await tester.enterText(amountField, '1234567890');
      await tester.pump();
      expect(typedInAmount(tester), '1250.50');
    },
  );

  testWidgets(
    'picking a category hides the keyboard, so the whole sheet shows',
    (tester) async {
      await open(tester);
      expect(focused(tester), isTrue);
      await typeAmount(tester, '5');
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.text('Comida'));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  testWidgets('the primary action and amount stay in view above the keyboard', (
    tester,
  ) async {
    await open(tester);
    tester.view.physicalSize = const Size(412, 892);
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final save = tester.getRect(find.byType(FilledButton));
    expect(save.bottom, lessThanOrEqualTo(892 - 330));
    expect(save.top, greaterThan(0));
    final amount = tester.getRect(amountField);
    expect(amount.top, greaterThan(0));
    expect(amount.bottom, lessThan(save.top));
    // Con el teclado abierto se puede seguir rellenando y guardar.
    await fillMovement(tester, amount: '40');
    await tester.tap(find.text('Guardar gasto'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['amountMinor'], '4000');
  });

  testWidgets('writing a note brings only the device keyboard', (tester) async {
    await open(tester);
    tester.view.physicalSize = const Size(412, 892);
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await typeAmount(tester, '5');
    await tester.ensureVisible(find.text('Comida'));
    await tester.tap(find.text('Comida'));
    await tester.pump();
    // Con el teclado abierto la hoja se desplaza: se baja hasta el botón.
    await tester.ensureVisible(find.text('Añadir nota'));
    await tester.tap(find.text('Añadir nota'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Nota'), findsOneWidget);
    // Los botones siguen sobre el teclado.
    final save = tester.getRect(find.byType(FilledButton));
    expect(save.bottom, lessThanOrEqualTo(892 - 330));
  });

  testWidgets('after "añadir otro" the keyboard comes back to the amount', (
    tester,
  ) async {
    await open(tester);
    await fillMovement(tester, amount: '8');
    // Se pasa a otro paso (el día) y el teclado se esconde.
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Hoy'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Hoy'));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.text('Guardar y añadir otro'));
    await tester.pumpAndSettle();
    expect(typedInAmount(tester), '');
    expect(focused(tester), isTrue);
  });
}
