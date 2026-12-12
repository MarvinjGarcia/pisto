import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

import 'amount_helpers.dart';
import 'movements_test.dart' show FakeMovements, space;
import 'quick_add_test.dart' show QuickFinance;

/// La hoja de alta usa el teclado numérico del dispositivo: un campo de texto de
/// verdad, no teclas dibujadas por la app (que se apilaban con el teclado del
/// teléfono al buscar una categoría o escribir una nota).
void main() {
  late FakeMovements repository;

  Future<void> open(WidgetTester tester) async {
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

  testWidgets('the amount is a numeric text field, ready to type into', (
    tester,
  ) async {
    await open(tester);
    final field = tester.widget<TextField>(amountField);
    expect(
      field.keyboardType,
      const TextInputType.numberWithOptions(decimal: true),
    );
    expect(field.enabled, isTrue);
    expect(focused(tester), isTrue, reason: 'el teclado se abre solo');
    // Ya no hay teclas dibujadas por la app.
    expect(find.widgetWithText(InkWell, '7'), findsNothing);
    expect(find.byIcon(LucideIcons.delete), findsNothing);
    expect(find.bySemanticsLabel('Punto decimal'), findsNothing);
  });

  testWidgets(
    'a comma from the keyboard is a decimal point, stored with a point',
    (tester) async {
      await open(tester);
      await typeAmount(tester, '12,5');
      expect(typedInAmount(tester), '12.5');
      await nextMovementStep(tester);
      await tester.tap(find.text('Comida'));
      await tester.pump();
      await nextMovementStep(tester);
      await tester.tap(find.text('Guardar'));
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
      expect(find.text('HNL 1,250.50'), findsOneWidget);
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
      await nextMovementStep(tester);
      expect(tester.testTextInput.isVisible, isFalse);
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
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['amountMinor'], '4000');
  });

  testWidgets(
    'searching a category or writing a note brings only the device keyboard',
    (tester) async {
      await open(tester);
      tester.view.physicalSize = const Size(412, 892);
      tester.view.viewInsets = const FakeViewPadding(bottom: 330);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await typeAmount(tester, '5');
      await nextMovementStep(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar categoría'),
        'com',
      );
      await tester.pump();
      expect(find.text('Comida'), findsOneWidget);
      await tester.tap(find.text('Comida'));
      await tester.pump();
      await nextMovementStep(tester);
      // Con el teclado abierto la hoja se desplaza: se baja hasta el botón.
      await tester.ensureVisible(find.text('Añadir nota'));
      await tester.tap(find.text('Añadir nota'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Nota'), findsOneWidget);
      // Los botones siguen sobre el teclado.
      final save = tester.getRect(find.byType(FilledButton));
      expect(save.bottom, lessThanOrEqualTo(892 - 330));
    },
  );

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
