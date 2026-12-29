import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/movements/category_tiles.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

import 'amount_helpers.dart';
import 'movement_flow_test.dart' show FlowFinance;
import 'movements_test.dart' show FakeMovements, record, space;

/// Pantallas reales, con lo que tapan arriba y abajo.
const _phones = <String, (Size, double, double)>{
  'iPhone 17': (Size(402, 874), 62, 34),
  'iPhone 17 Pro Max': (Size(440, 956), 62, 34),
  'iPhone SE': (Size(375, 667), 20, 0),
  'Pixel': (Size(412, 915), 36, 24),
};

void main() {
  late FakeMovements repository;
  var batches = 0;
  setUp(() {
    repository = FakeMovements();
    batches = 0;
  });

  setUpAll(() async {
    final fonts = FontLoader('Gabarito')
      ..addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
    await fonts.load();
  });

  Future<void> open(
    WidgetTester tester, {
    String phone = 'iPhone 17',
    double scale = 1,
    Map<String, dynamic>? correct,
    Map<String, dynamic>? repeat,
  }) async {
    final (size, top, bottom) = _phones[phone]!;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showQuickAdd(
                  context,
                  workspace: space,
                  finance: FlowFinance(),
                  repository: repository,
                  movement: correct == null ? null : Movement(correct),
                  template: repeat == null ? null : Movement(repeat),
                  onBatch: () => batches++,
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  bool isOpen() => find.byType(QuickAddSheet).evaluate().isNotEmpty;

  group('everything is in view without scrolling', () {
    for (final phone in _phones.keys) {
      testWidgets(phone, (tester) async {
        await open(tester, phone: phone);
        final (size, _, bottom) = _phones[phone]!;
        final save = tester.getRect(find.byType(FilledButton));
        expect(save.bottom, lessThanOrEqualTo(size.height - bottom));
        var last = 0.0;
        for (final key in ['1', '5', '9', '.', '0', amountKeypadDelete]) {
          final button = find.byKey(amountKeypadKey(key));
          expect(button.hitTestable(), findsOneWidget, reason: key);
          final rect = tester.getRect(button);
          expect(rect.height, greaterThanOrEqualTo(40), reason: key);
          last = rect.bottom;
        }
        expect(last, lessThanOrEqualTo(save.top));
        expect(find.byKey(movementDateKey).hitTestable(), findsOneWidget);
        expect(find.byKey(movementNoteKey).hitTestable(), findsOneWidget);
        expect(amountField.hitTestable(), findsOneWidget);
        expect(find.text('Efectivo').hitTestable(), findsOneWidget);
        // Las categorías, enteras por encima del teclado.
        final food = find.text('Comida');
        expect(food.hitTestable(), findsOneWidget);
        final keypad = tester.getRect(find.byType(AmountKeypad));
        expect(tester.getRect(food).bottom, lessThanOrEqualTo(keypad.top));
        if (phone != 'iPhone SE') {
          final all = tester.getRect(find.byKey(movementCategoryAllKey));
          expect(all.bottom, lessThanOrEqualTo(keypad.top));
        }
        expect(tester.takeException(), isNull);
      });
    }

    for (final phone in _phones.keys) {
      testWidgets('both accounts of a transfer, on $phone', (tester) async {
        await open(tester, phone: phone);
        await tester.tap(find.text('Transferir'));
        await tester.pumpAndSettle();
        final keypad = tester.getRect(find.byType(AmountKeypad));
        final row = find.byKey(const ValueKey('transfer-destinations'));
        final cards = tester.getRect(row);
        // En un teléfono bajo se llega deslizando; en los demás, enteras.
        if (phone == 'iPhone SE') {
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          expect(tester.getRect(row).bottom, lessThanOrEqualTo(keypad.top + 1));
        } else {
          expect(cards.bottom, lessThanOrEqualTo(keypad.top));
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('with large text it all scrolls instead', (tester) async {
      await open(tester, phone: 'iPhone SE', scale: 1.8);
      expect(tester.takeException(), isNull);
      await typeAmount(tester, '12');
      expect(typedInAmount(tester), '12');
      expect(find.text('Elige una categoría').hitTestable(), findsOneWidget);
    });
  });

  group('closing', () {
    testWidgets('with nothing written just closes', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
    });

    testWidgets('with an amount asks first, and keeps it', (tester) async {
      await open(tester);
      await typeAmount(tester, '1250');
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      await tester.tap(find.text('Seguir aquí'));
      await tester.pumpAndSettle();
      expect(isOpen(), isTrue);
      expect(shownInAmount(tester), '1,250');
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      expect(repository.saves, isEmpty);
    });

    testWidgets("the phone's own back asks too", (tester) async {
      await open(tester);
      await typeAmount(tester, '5');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      // Volver otra vez cierra la pregunta, no la hoja.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsNothing);
      expect(isOpen(), isTrue);
    });

    testWidgets('back from the note returns to the keypad', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(movementNoteKey));
      await tester.pumpAndSettle();
      expect(find.byType(AmountKeypad), findsNothing);
      // Se escribe directamente en ella: el foco deja el importe.
      final note = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Nota'),
      );
      expect(note.focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(isOpen(), isTrue);
      expect(find.byType(AmountKeypad), findsOneWidget);
    });

    testWidgets('"Varios" asks before leaving what was written', (
      tester,
    ) async {
      await open(tester);
      await typeAmount(tester, '5');
      await tester.tap(find.byTooltip('Anotar varios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seguir aquí'));
      await tester.pumpAndSettle();
      expect(batches, 0);
      expect(isOpen(), isTrue);
      await tester.tap(find.byTooltip('Anotar varios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(batches, 1);
      expect(isOpen(), isFalse);
    });

    testWidgets('after an uncertain save it says what to check', (
      tester,
    ) async {
      await open(tester);
      await fillMovement(tester);
      repository.fail = true;
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin confirmar?'), findsOneWidget);
      await tester.tap(find.text('Seguir aquí'));
      await tester.pumpAndSettle();
      // Lo escrito sigue ahí, listo para reintentar.
      expect(typedInAmount(tester), '5');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      expect(repository.saves, hasLength(1));
    });

    testWidgets('a correction asks only if something changed', (tester) async {
      await open(tester, correct: record());
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      await open(tester, correct: record());
      await tester.tap(find.byKey(movementNoteKey));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nota'), 'Cena');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.text('Se perderán los cambios que hiciste.'), findsOneWidget);
    });
  });

  group('repeating', () {
    testWidgets('brings the data with today as the date', (tester) async {
      await open(
        tester,
        repeat: record()
          ..['entries'] = [
            {
              'account_id': 'bank',
              'account_name': 'Banco',
              'currency': 'HNL',
              'amount_minor': '-125050',
            },
          ],
      );
      expect(shownInAmount(tester), '1,250.50');
      expect(find.text('Hoy'), findsOneWidget);
      expect(find.text('Almuerzo'), findsWidgets);
      // Tal como viene no hay nada que perder.
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
    });

    testWidgets('an account no longer active falls back to the usual one', (
      tester,
    ) async {
      await open(
        tester,
        repeat: record()
          ..['entries'] = [
            {
              'account_id': 'gone',
              'account_name': 'Cerrada',
              'currency': 'HNL',
              'amount_minor': '-1250',
            },
          ],
      );
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['accountId'], 'cash');
    });
  });
}
