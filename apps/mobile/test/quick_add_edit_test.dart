import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

import 'amount_helpers.dart';

import 'movements_test.dart' show FakeMovements, record, space;
import 'quick_add_test.dart' show QuickFinance;

Map<String, dynamic> entry(String account, String minor, [String? name]) => {
  'account_id': account,
  'account_name': name ?? account,
  'currency': 'HNL',
  'amount_minor': minor,
};

Map<String, dynamic> expense({
  String account = 'cash',
  String minor = '-1250',
  String note = 'Almuerzo',
  String at = '2026-10-09T18:30:00Z',
}) => record()
  ..['entries'] = [entry(account, minor)]
  ..['note'] = note
  ..['occurred_at'] = at;

void main() {
  late FakeMovements repository;
  late MemoryUsageStore usage;

  Future<void> edit(WidgetTester tester, Map<String, dynamic> data) async {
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
                usage: usage,
                movement: Movement(data),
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

  FilledButton primary(WidgetTester tester) => tester.widget<FilledButton>(
    find.widgetWithText(FilledButton, 'Guardar cambios'),
  );

  setUp(() {
    repository = FakeMovements();
    usage = MemoryUsageStore();
  });

  test('typed amounts come back from minor units as they are keyed', () {
    expect(typedAmount(BigInt.from(1250)), '12.50');
    expect(typedAmount(BigInt.from(1200)), '12');
    expect(typedAmount(BigInt.from(5)), '0.05');
    expect(typedAmount(BigInt.from(100)), '1');
    expect(typedAmount(BigInt.parse('9007199254740991')), '90071992547409.91');
  });

  testWidgets('opens filled in, with the type fixed and no "añadir otro"', (
    tester,
  ) async {
    await edit(tester, expense());
    expect(find.text('Corregir movimiento'), findsOneWidget);
    expect(find.text('Nuevo movimiento'), findsNothing);
    expect(find.byType(SegmentedButton<String>), findsNothing);
    expect(find.widgetWithText(Chip, 'Gasto'), findsOneWidget);
    expect(find.text('12.50'), findsOneWidget);
    // Al corregir no se abre el teclado solo: primero se ve el movimiento.
    expect(tester.widget<TextField>(amountField).focusNode!.hasFocus, isFalse);
    await tester.tap(amountField);
    await tester.pump();
    expect(tester.widget<TextField>(amountField).focusNode!.hasFocus, isTrue);
    expect(find.text('Almuerzo'), findsOneWidget, reason: 'la nota ya abierta');
    // La categoría elegida es una ficha marcada, no un chip.
    expect(
      tester.getSemantics(find.bySemanticsLabel('Comida').first),
      isSemantics(isButton: true, isSelected: true),
    );
    expect(find.text('Guardar y añadir otro'), findsNothing);
    expect(primary(tester).onPressed, isNotNull);
  });

  testWidgets(
    'saves with PATCH, the same data, no operation and the same time',
    (tester) async {
      await edit(tester, expense());
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(repository.edited, 'movement');
      final saved = repository.saves.single;
      expect(saved['kind'], 'expense');
      expect(saved['accountId'], 'cash');
      expect(saved['categoryId'], 'food');
      expect(saved['amountMinor'], '1250');
      expect(saved['note'], 'Almuerzo');
      expect(saved.containsKey('operationId'), isFalse);
      expect(
        DateTime.parse(saved['occurredAt'] as String),
        DateTime.parse('2026-10-09T18:30:00Z'),
      );
      expect(
        await usage.lastAccount('ws'),
        isNull,
        reason: 'corregir no cambia la cuenta recordada',
      );
      expect(find.text('Corregir movimiento'), findsNothing);
    },
  );

  testWidgets('a changed amount, category, note and day are what is sent', (
    tester,
  ) async {
    await edit(tester, expense());
    await tester.enterText(amountField, '');
    await tester.pump();
    await typeAmount(tester, '75');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ayer'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Cena');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    final saved = repository.saves.single;
    expect(saved['amountMinor'], '7500');
    expect(saved['note'], 'Cena');
    final when = DateTime.parse(saved['occurredAt'] as String).toLocal();
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    expect(
      DateTime(when.year, when.month, when.day),
      DateTime(yesterday.year, yesterday.month, yesterday.day),
    );
    expect(
      when.hour,
      DateTime.parse('2026-10-09T18:30:00Z').toLocal().hour,
      reason: 'conserva la hora original',
    );
  });

  testWidgets('a transfer keeps both accounts and no category', (tester) async {
    await edit(
      tester,
      record(kind: 'transfer')
        ..['category_id'] = null
        ..['entries'] = [entry('cash', '-2000'), entry('bank', '2000')],
    );
    expect(find.widgetWithText(Chip, 'Transferencia'), findsOneWidget);
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    final saved = repository.saves.single;
    expect(saved['kind'], 'transfer');
    expect(saved['accountId'], 'cash');
    expect(saved['destinationAccountId'], 'bank');
    expect(saved['amountMinor'], '2000');
    expect(saved.containsKey('categoryId'), isFalse);
  });

  testWidgets('an income is read from its positive entry', (tester) async {
    await edit(
      tester,
      record(kind: 'income')
        ..['category_id'] = 'salary'
        ..['entries'] = [entry('bank', '10000')],
    );
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    final saved = repository.saves.single;
    expect(saved['kind'], 'income');
    expect(saved['accountId'], 'bank');
    expect(saved['categoryId'], 'salary');
    expect(saved['amountMinor'], '10000');
  });

  testWidgets('an uncertain answer is retried with exactly the same data', (
    tester,
  ) async {
    repository.fail = true;
    await edit(tester, expense());
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.text('Respuesta incierta'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Reintentar'));
    await tester.pumpAndSettle();
    expect(repository.saves, hasLength(2));
    expect(repository.saves[1], repository.saves[0]);
    expect(repository.edited, 'movement');
    expect(find.text('Corregir movimiento'), findsNothing);
  });

  testWidgets('an archived account must be replaced before saving', (
    tester,
  ) async {
    await edit(tester, expense(account: 'old'));
    expect(
      find.textContaining('ya no está activa'),
      findsOneWidget,
      reason: 'explica por qué no se puede guardar',
    );
    expect(primary(tester).onPressed, isNull);
    await tester.tap(find.byTooltip('Cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('bank').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('ya no está activa'), findsNothing);
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['accountId'], 'bank');
  });

  testWidgets('a movement whose category is gone asks for a category again', (
    tester,
  ) async {
    await edit(tester, expense()..['category_id'] = 'archived-category');
    expect(primary(tester).onPressed, isNull);
    await tester.tap(find.bySemanticsLabel('Comida').first);
    await tester.pump();
    expect(primary(tester).onPressed, isNotNull);
  });
}
