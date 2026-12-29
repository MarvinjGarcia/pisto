import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/movements/movement_flow.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/batch/batch_add_sheet.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movements_test.dart' show FakeMovements, space;
import 'movements_test.dart' as fixtures show accounts;
import 'widget_test.dart' show FakeFinance;

class BatchFinance extends FakeFinance {
  @override
  Future<List<Account>> accounts(String id) async => List.of(fixtures.accounts);

  @override
  Future<List<Category>> categories(String id) async => const [
    Category(
      id: 'salary',
      name: 'Salario',
      kind: 'income',
      color: null,
      icon: 'briefcase-business',
      archived: false,
    ),
    Category(
      id: 'food',
      name: 'Comida',
      kind: 'expense',
      color: null,
      icon: 'utensils',
      archived: false,
    ),
    Category(
      id: 'fuel',
      name: 'Gasolina',
      kind: 'expense',
      color: null,
      icon: 'fuel',
      archived: false,
    ),
    Category(
      id: 'home',
      name: 'Casa',
      kind: 'expense',
      color: null,
      icon: 'house',
      archived: false,
    ),
  ];
}

/// Guarda el primero y falla en el segundo.
class _SecondFails extends FakeMovements {
  @override
  Future<String?> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  }) {
    this.fail = saves.length == 1;
    return super.saveMovement(workspace, data, id: id);
  }
}

void main() {
  late FakeMovements repository;
  late MemoryUsageStore usage;
  int? result;
  // Domingo 13 de diciembre de 2026, 6:30 p. m.
  final now = DateTime(2026, 12, 13, 18, 30);

  setUp(() {
    repository = FakeMovements();
    usage = MemoryUsageStore();
    result = null;
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await usage.saveLastAccount('ws', 'bank');
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showBatchAdd(
                context,
                workspace: space,
                finance: BatchFinance(),
                repository: repository,
                usage: usage,
                now: () => now,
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

  /// Guarda y deja pasar la pausa con la que se ve la última palomita.
  Future<void> save(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(batchTextKey), text);
    await tester.pump();
  }

  testWidgets('writes a list, reviews it and saves every movement', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Anotar varios'), findsOneWidget);
    expect(find.text('Revisar'), findsOneWidget);

    await write(tester, '150 almuerzo\nayer 800 gasolina\n+12000 sueldo\nhola');
    expect(
      find.textContaining('Entendí 3 movimientos · L 950.00 en gastos'),
      findsOneWidget,
    );
    expect(find.textContaining('1 línea sin importe'), findsOneWidget);

    await tester.tap(find.text('Revisar 3 movimientos'));
    await tester.pumpAndSettle();
    // Categorías sugeridas: el tema de la nota y el nombre.
    expect(find.text('Comida · sugerida'), findsOneWidget);
    expect(find.text('Gasolina · sugerida'), findsOneWidget);
    expect(find.text('Salario · sugerida'), findsOneWidget);
    expect(find.textContaining('Hoy ·'), findsOneWidget);
    expect(find.text('«hola»'), findsOneWidget);

    await save(tester, 'Guardar 3 movimientos');
    expect(result, 3);
    expect(repository.saves, hasLength(3));
    expect(repository.saves.map((s) => s['accountId']).toSet(), {'bank'});
    expect(repository.saves.map((s) => s['operationId']).toSet(), hasLength(3));
    final gas = repository.saves.firstWhere((s) => s['note'] == 'Gasolina');
    expect(gas['categoryId'], 'fuel');
    expect(gas['amountMinor'], '80000');
    expect(gas['kind'], 'expense');
    expect(
      DateTime.parse(gas['occurredAt']! as String).toLocal(),
      DateTime(2026, 12, 12, 12, 0, 1),
    );
    final salary = repository.saves.firstWhere((s) => s['note'] == 'Sueldo');
    expect(salary['kind'], 'income');
    expect(salary['categoryId'], 'salary');
    expect(await usage.lastAccount('ws'), 'bank');
  });

  testWidgets('asks for missing categories and shares the choice', (
    tester,
  ) async {
    await open(tester);
    await write(tester, '300 don pancho\n120 don pancho');
    await tester.tap(find.text('Revisar 2 movimientos'));
    await tester.pumpAndSettle();
    expect(find.text('Elige la categoría'), findsNWidgets(2));
    expect(find.text('Elegir 2 categorías'), findsOneWidget);

    // El botón lleva a la primera que falta.
    await tester.tap(find.text('Elegir 2 categorías'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar categoría'),
      'casa',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Casa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    // La otra con la misma nota la tomó también.
    expect(find.text('Elige la categoría'), findsNothing);
    expect(find.text('Casa'), findsOneWidget);
    expect(find.text('Casa · sugerida'), findsOneWidget);

    await save(tester, 'Guardar 2 movimientos');
    expect(repository.saves.map((s) => s['categoryId']), ['home', 'home']);
  });

  testWidgets('edits and removes a movement before saving', (tester) async {
    await open(tester);
    await write(tester, '150 almuerzo\n90 cena');
    await tester.tap(find.text('Revisar 2 movimientos'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cena'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(find.text('Cena'), findsNothing);

    await tester.tap(find.text('Almuerzo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Importe'), '175.5');
    await tester.tap(find.text('Ayer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ayer ·'), findsOneWidget);
    expect(find.text('−L 175.50'), findsOneWidget);

    await save(tester, 'Guardar 1 movimiento');
    expect(repository.saves.single['amountMinor'], '17550');
    expect(result, 1);
  });

  testWidgets('a failure keeps what was saved and retries the same one', (
    tester,
  ) async {
    await open(tester);
    await write(tester, '150 almuerzo\n800 gasolina');
    await tester.tap(find.text('Revisar 2 movimientos'));
    await tester.pumpAndSettle();
    repository.fail = true;
    await save(tester, 'Guardar 2 movimientos');
    expect(find.textContaining('Reintenta lo que falta'), findsOneWidget);
    expect(find.text('Reintentar (2)'), findsOneWidget);
    expect(result, isNull);

    await save(tester, 'Reintentar (2)');
    expect(result, 2);
    // El primero se reintentó con el mismo identificador: no se duplica.
    expect(repository.saves, hasLength(3));
    expect(
      repository.saves[0]['operationId'],
      repository.saves[1]['operationId'],
    );
  });

  testWidgets('going back to the text keeps what was written', (tester) async {
    await open(tester);
    await write(tester, '150 almuerzo');
    await tester.tap(find.text('Revisar 1 movimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver a escribir'));
    await tester.pumpAndSettle();
    expect(find.text('150 almuerzo'), findsOneWidget);
    expect(repository.saves, isEmpty);
  });

  group('going back to the text after a partial save', () {
    Future<void> halfway(
      WidgetTester tester,
      String text,
      int count, {
      String back = 'Volver a escribir',
    }) async {
      repository = _SecondFails();
      await open(tester);
      await write(tester, text);
      await tester.tap(find.text('Revisar $count movimientos'));
      await tester.pumpAndSettle();
      await save(tester, 'Guardar $count movimientos');
      expect(find.text('Reintentar (${count - 1})'), findsOneWidget);
      await tester.tap(find.text(back));
      await tester.pumpAndSettle();
    }

    String written(WidgetTester tester) =>
        tester.widget<TextField>(find.byKey(batchTextKey)).controller!.text;

    testWidgets('what was saved is not saved again', (tester) async {
      await halfway(tester, '150 almuerzo\n800 gasolina', 2);
      expect(written(tester), '800 gasolina');
      await write(tester, '800 gasolina\n90 taxi casa');
      await tester.tap(find.text('Revisar 2 movimientos'));
      await tester.pumpAndSettle();
      // El guardado sigue en la lista, a la vista y aparte.
      expect(find.text('Almuerzo'), findsOneWidget);
      await save(tester, 'Guardar 2 movimientos');
      expect(result, 3);
      final amounts = [
        for (final data in repository.saves) data['amountMinor'],
      ];
      expect(amounts, ['15000', '80000', '80000', '9000']);
      // El que se quedó en duda va con su mismo identificador.
      expect(
        repository.saves[2]['operationId'],
        repository.saves[1]['operationId'],
      );
      expect({
        for (final data in repository.saves) data['operationId'],
      }, hasLength(3));
    });

    testWidgets('also from "Corregir el texto", to fix a line', (tester) async {
      await halfway(
        tester,
        '150 almuerzo\n800 gasolina\npan',
        2,
        back: 'Corregir el texto',
      );
      expect(written(tester), '800 gasolina\npan');
      await write(tester, '800 gasolina\n25 pan');
      await tester.tap(find.text('Revisar 2 movimientos'));
      await tester.pumpAndSettle();
      expect(find.text('Almuerzo'), findsOneWidget);
      expect(find.text('Gasolina'), findsWidgets);
    });

    testWidgets('the day of a heading still counts for what is left', (
      tester,
    ) async {
      await halfway(tester, 'ayer\n150 almuerzo\n800 gasolina', 2);
      expect(written(tester), 'ayer\n800 gasolina');
      await tester.tap(find.text('Revisar 1 movimiento'));
      await tester.pumpAndSettle();
      await save(tester, 'Guardar 1 movimiento');
      expect(result, 2);
      final days = {
        for (final data in repository.saves)
          DateTime.parse(data['occurredAt']! as String).toLocal().day,
      };
      expect(days, {12});
    });

    testWidgets('leaving from the text still counts what was saved', (
      tester,
    ) async {
      await halfway(tester, '150 almuerzo\n800 gasolina', 2);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(result, 1);
    });
  });

  testWidgets('what was removed while reviewing does not come back', (
    tester,
  ) async {
    await open(tester);
    await write(tester, '150 almuerzo\n800 gasolina');
    await tester.tap(find.text('Revisar 2 movimientos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Almuerzo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver a escribir'));
    await tester.pumpAndSettle();
    expect(find.text('800 gasolina'), findsOneWidget);
  });

  group('closing', () {
    final question = find.text('¿Salir sin guardar?');

    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
    }

    Future<void> answer(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('with nothing written just closes', (tester) async {
      await open(tester);
      await write(tester, '  \n ');
      await close(tester);
      expect(question, findsNothing);
      expect(result, 0);
    });

    testWidgets('with a list written asks first, and keeps it', (tester) async {
      await open(tester);
      await write(tester, '150 almuerzo\nhola');
      await close(tester);
      expect(question, findsOneWidget);
      expect(find.text('Se perderá lo que llevas escrito.'), findsOneWidget);
      await answer(tester, 'Seguir aquí');
      expect(result, isNull);
      expect(find.text('150 almuerzo\nhola'), findsOneWidget);
      await close(tester);
      await answer(tester, 'Descartar');
      expect(result, 0);
      expect(find.text('Anotar varios'), findsNothing);
      expect(repository.saves, isEmpty);
    });

    testWidgets("the phone's own back asks too, also while reviewing", (
      tester,
    ) async {
      await open(tester);
      await write(tester, '150 almuerzo');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      // Volver otra vez cierra la pregunta, no la hoja.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      await tester.tap(find.text('Revisar 1 movimiento'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      await answer(tester, 'Seguir aquí');
      expect(find.text('Almuerzo'), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('halfway through says what stays, and counts it', (
      tester,
    ) async {
      final halfway = _SecondFails();
      repository = halfway;
      await open(tester);
      await write(tester, '150 almuerzo\n800 gasolina');
      await tester.tap(find.text('Revisar 2 movimientos'));
      await tester.pumpAndSettle();
      await save(tester, 'Guardar 2 movimientos');
      expect(find.text('Reintentar (1)'), findsOneWidget);
      await close(tester);
      expect(
        find.text('Lo que ya se guardó se queda. Se perderá lo que falta.'),
        findsOneWidget,
      );
      await answer(tester, 'Descartar');
      expect(result, 1);
    });

    testWidgets('after saving them all it does not ask', (tester) async {
      await open(tester);
      await write(tester, '150 almuerzo');
      await tester.tap(find.text('Revisar 1 movimiento'));
      await tester.pumpAndSettle();
      await save(tester, 'Guardar 1 movimiento');
      expect(question, findsNothing);
      expect(result, 1);
    });
  });

  testWidgets('«Varios» in quick add hands over to the batch', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var batch = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showQuickAdd(
                context,
                workspace: space,
                finance: BatchFinance(),
                repository: repository,
                onBatch: () => batch = true,
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Anotar varios'));
    await tester.pumpAndSettle();
    expect(batch, isTrue);
    expect(find.byKey(movementFlowScreenKey), findsNothing);
  });
}
