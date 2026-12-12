import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/accounts/account_mini_card.dart';
import 'package:money_manager/features/accounts/account_picker.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';
import 'package:money_manager/features/movements/movement_type_selector.dart';
import 'package:money_manager/features/movements/movement_flow.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'amount_helpers.dart';

import 'movements_test.dart' show FakeMovements, record, space;
import 'movements_test.dart' as fixtures show accounts, categories;
import 'widget_test.dart' show FakeFinance;

class QuickFinance extends FakeFinance {
  QuickFinance([List<Category>? custom])
    : custom = custom ?? fixtures.categories;
  final List<Category> custom;
  bool failLoad = false;
  @override
  Future<List<Account>> accounts(String id) async {
    if (failLoad) throw Exception('private');
    return List.of(fixtures.accounts);
  }

  @override
  Future<List<Category>> categories(String id) async => custom;
}

class StyledQuickFinance extends QuickFinance {
  @override
  Future<List<Account>> accounts(String id) async => [
    Account(
      id: 'cash',
      name: 'Efectivo',
      currency: 'HNL',
      balance: BigInt.zero,
      included: true,
      archived: false,
      kind: 'cash',
    ),
    Account(
      id: 'bank',
      name: 'Cuenta principal',
      currency: 'HNL',
      balance: BigInt.zero,
      included: true,
      archived: false,
      kind: 'bank',
    ),
  ];
}

/// Movimientos recientes a medida, para probar el orden por uso.
class ScriptedMovements extends FakeMovements {
  ScriptedMovements(this.recent);
  final List<Map<String, dynamic>> recent;
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    return MovementPage({
      'items': recent,
      'total': recent.length,
      'summary': <Object>[],
    });
  }
}

/// Rechaza definitivamente (400) el primer intento.
class RejectingMovements extends FakeMovements {
  @override
  Future<void> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  }) async {
    saves.add(Map.of(data));
    if (saves.length == 1) {
      throw const ApiException('Datos no válidos', status: 400);
    }
  }
}

Category cat(String id, String name, {String kind = 'expense'}) => Category(
  id: id,
  name: name,
  kind: kind,
  color: null,
  icon: null,
  archived: false,
);

String? picked;

/// La hoja para elegir cuenta, abierta sola: Registrar ya enseña las cuentas
/// en fila, y la hoja queda para corregir un movimiento y para el resumen.
Future<void> openPicker(WidgetTester tester) async {
  final accounts = await StyledQuickFinance().accounts('ws');
  picked = null;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => picked = await showAccountPicker(
              context,
              title: 'Cuenta',
              accounts: accounts,
              selected: 'cash',
            ),
            child: const Text('Elegir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Elegir'));
  await tester.pumpAndSettle();
}

void main() {
  late FakeMovements repository;
  late QuickFinance finance;
  late MemoryUsageStore usage;
  bool? result;

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> open(WidgetTester tester) async {
    tall(tester);
    result = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showQuickAdd(
                context,
                workspace: space,
                finance: finance,
                repository: repository,
                usage: usage,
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

  Future<void> type(WidgetTester tester, String keys) =>
      typeAmount(tester, keys);

  final searchField = find.widgetWithText(TextField, 'Buscar categoría');

  FilledButton primary(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton).first);

  setUp(() {
    repository = FakeMovements();
    finance = QuickFinance();
    usage = MemoryUsageStore();
  });

  testWidgets('saves an expense with a category, an amount and the defaults', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Nuevo movimiento'), findsOneWidget);
    expect(primary(tester).onPressed, isNull);
    await type(tester, '1250');
    expect(find.text('HNL 1,250'), findsOneWidget);
    await nextMovementStep(tester);
    expect(primary(tester).onPressed, isNull, reason: 'falta la categoría');
    await tester.tap(find.text('Comida'));
    await tester.pump();
    await nextMovementStep(tester);
    expect(primary(tester).onPressed, isNotNull);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final saved = repository.saves.single;
    expect(saved['kind'], 'expense');
    expect(saved['categoryId'], 'food');
    expect(saved['accountId'], 'cash');
    expect(saved['amountMinor'], '125000');
    expect(saved['operationId'], isA<String>());
    final when = DateTime.parse(saved['occurredAt'] as String);
    expect(DateTime.now().difference(when).inMinutes.abs(), lessThan(2));
    expect(result, isTrue);
    expect(find.text('Nuevo movimiento'), findsNothing);
  });

  testWidgets('the first step goes straight to the amount, nothing to read', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.text('Empieza por el importe'), findsNothing);
    expect(find.text('Elige el tipo de movimiento y la cuenta.'), findsNothing);
    expect(find.textContaining('Paso'), findsNothing);
    // El número de paso no se dibuja como texto, pero se anuncia igualmente.
    expect(find.bySemanticsLabel('Paso 1 de 3'), findsOneWidget);
    // El título de las demás pantallas sigue ahí.
    await type(tester, '5');
    await nextMovementStep(tester);
    expect(find.text('¿De qué se trata?'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the amount is huge and only shrinks when the figure is long', (
    tester,
  ) async {
    await open(tester);
    double size() => tester.widget<TextField>(amountField).style!.fontSize!;
    await type(tester, '123456');
    expect(size(), 64);
    await type(tester, '7');
    expect(size(), 52);
    await type(tester, '89');
    expect(size(), 40);
  });

  testWidgets('the accounts are little cards in a row, chosen with one tap', (
    tester,
  ) async {
    await open(tester);
    bool chosen(String id) => tester
        .widget<Semantics>(find.byKey(accountMiniCardKey(id)))
        .properties
        .selected!;
    // Las cuentas de prueba se llaman como su id; la elegida por omisión es «cash».
    expect(find.text('¿De qué cuenta sale?'), findsOneWidget);
    expect(chosen('cash'), isTrue);
    expect(chosen('bank'), isFalse);
    // Sin abrir otra hoja: tocar la tarjeta la elige.
    await tester.tap(find.byKey(accountMiniCardKey('bank')));
    await tester.pumpAndSettle();
    expect(find.byKey(accountPickerSheetKey), findsNothing);
    expect(chosen('bank'), isTrue);
    expect(chosen('cash'), isFalse);
    await tester.tap(find.byKey(movementTypeOptionKey('income')));
    await tester.pumpAndSettle();
    expect(find.text('¿A qué cuenta entra?'), findsOneWidget);
  });

  testWidgets('the chosen movement type is the one in ink', (tester) async {
    await open(tester);
    final ink = Theme.of(tester.element(find.byType(MovementTypeSelector)))
        .colorScheme
        .onSurface;
    Color? fill(String kind) =>
        (tester
                    .widget<AnimatedContainer>(
                      find.descendant(
                        of: find.byKey(movementTypeOptionKey(kind)),
                        matching: find.byType(AnimatedContainer),
                      ),
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(fill('expense'), ink);
    expect(fill('income'), isNot(ink));
    await tester.tap(find.byKey(movementTypeOptionKey('income')));
    await tester.pumpAndSettle();
    expect(fill('income'), ink);
    expect(fill('expense'), isNot(ink));
  });

  testWidgets('selects the movement type from three pills', (tester) async {
    await open(tester);
    expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(MovementTypeSelector), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(
      tester
          .widget<Semantics>(find.byKey(movementTypeOptionKey('expense')))
          .properties
          .selected,
      isTrue,
    );
    await tester.tap(find.byKey(movementTypeOptionKey('income')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Semantics>(find.byKey(movementTypeOptionKey('income')))
          .properties
          .selected,
      isTrue,
    );
  });

  testWidgets('account picker reuses each configured account type', (
    tester,
  ) async {
    await openPicker(tester);
    expect(find.byKey(accountPickerSheetKey), findsOneWidget);
    expect(
      find.text(
        'El icono y el color dependen del tipo configurado en cada cuenta.',
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(accountPickerSheetKey),
        matching: find.text('Efectivo · HNL'),
      ),
      findsOneWidget,
    );
    expect(find.text('Cuenta bancaria · HNL'), findsOneWidget);
    await tester.tap(find.byKey(accountPickerOptionKey('bank')));
    await tester.pumpAndSettle();
    expect(picked, 'bank');
  });

  testWidgets('the account picker has flat rows, the chosen one in ink', (
    tester,
  ) async {
    await openPicker(tester);
    final sheet = find.byKey(accountPickerSheetKey);
    // Sin la flecha de «navegar» en cada fila: tocar una la elige.
    expect(
      find.descendant(
        of: sheet,
        matching: find.byIcon(LucideIcons.chevronRight),
      ),
      findsNothing,
    );
    // Solo la elegida lleva marca, y es una palomita de tinta.
    final check = find.descendant(
      of: sheet,
      matching: find.byIcon(LucideIcons.check),
    );
    expect(check, findsOneWidget);
    final disc = tester.widget<Container>(
      find.ancestor(of: check, matching: find.byType(Container)).first,
    );
    expect(
      (disc.decoration as BoxDecoration).color,
      Theme.of(tester.element(sheet)).colorScheme.onSurface,
    );
  });

  testWidgets('proposes the last used account and remembers the new one', (
    tester,
  ) async {
    await usage.saveLastAccount('ws', 'bank');
    await open(tester);
    expect(find.text('bank'), findsOneWidget);
    await fillMovement(tester, amount: '5');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['accountId'], 'bank');
    expect(await usage.lastAccount('ws'), 'bank');
  });

  testWidgets('an archived remembered account falls back to the first active', (
    tester,
  ) async {
    await usage.saveLastAccount('ws', 'old');
    await open(tester);
    expect(find.text('cash'), findsOneWidget);
    expect(find.text('old'), findsNothing);
  });

  testWidgets('categories follow recent use and the rest are grouped', (
    tester,
  ) async {
    finance = QuickFinance([
      for (var i = 1; i <= 10; i++)
        cat('c$i', 'Cat ${i.toString().padLeft(2, '0')}'),
    ]);
    Map<String, dynamic> spent(String id) => record()..['category_id'] = id;
    repository = ScriptedMovements([
      spent('c10'),
      spent('c10'),
      spent('c10'),
      spent('c9'),
    ]);
    await open(tester);
    await type(tester, '5');
    await nextMovementStep(tester);
    final first = tester.getTopLeft(find.text('Cat 10'));
    final second = tester.getTopLeft(find.text('Cat 09'));
    expect(first.dy, second.dy);
    expect(first.dx, lessThan(second.dx));
    expect(find.text('Cat 07'), findsNothing);
    expect(find.text('Otras categorías'), findsOneWidget);
    await tester.tap(find.text('Otras categorías'));
    await tester.pumpAndSettle();
    expect(find.text('Cat 07'), findsOneWidget);
    expect(find.text('Cat 10'), findsOneWidget);
  });

  testWidgets('search finds categories that are not among the most used', (
    tester,
  ) async {
    finance = QuickFinance([
      for (var i = 1; i <= 10; i++)
        cat('c$i', 'Cat ${i.toString().padLeft(2, '0')}'),
    ]);
    await open(tester);
    await type(tester, '5');
    await nextMovementStep(tester);
    await tester.tap(find.text('Otras categorías'));
    await tester.pumpAndSettle();
    expect(find.text('Cat 09'), findsNothing);
    await tester.enterText(searchField, 'cat 09');
    await tester.pump();
    expect(find.text('Cat 09'), findsOneWidget);
    expect(find.text('Cat 01'), findsNothing);
    await tester.enterText(searchField, 'zzz');
    await tester.pump();
    expect(find.text('No hay categorías para esa búsqueda.'), findsOneWidget);
  });

  testWidgets(
    'an uncertain answer keeps the same operation and exact payload',
    (tester) async {
      repository.fail = true;
      await open(tester);
      await fillMovement(tester, amount: '12.5');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['amountMinor'], '1250');
      expect(find.text('Respuesta incierta'), findsOneWidget);
      expect(find.text('Guardar y añadir otro'), findsNothing);
      // Bloqueado: el importe ya no se puede cambiar.
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, LucideIcons.arrowLeft),
            )
            .onPressed,
        isNull,
      );
      expect(find.byIcon(LucideIcons.pencil), findsNothing);
      expect(find.text('HNL 12.5'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(repository.saves[1], repository.saves[0]);
      expect(result, isTrue);
    },
  );

  testWidgets(
    'a definitive rejection unlocks the sheet so it can be corrected',
    (tester) async {
      repository = RejectingMovements();
      await open(tester);
      await fillMovement(tester, amount: '7');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Datos no válidos'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
      await tester.tap(find.byTooltip('Atrás'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Atrás'));
      await tester.pumpAndSettle();
      await type(tester, '5');
      await nextMovementStep(tester);
      await nextMovementStep(tester);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves.length, 2);
      expect(repository.saves[1]['amountMinor'], '7500');
      expect(result, isTrue);
    },
  );

  testWidgets(
    'a transfer goes to another active account of the same currency',
    (tester) async {
      await open(tester);
      await tester.tap(find.text('Transferencia'));
      await tester.pumpAndSettle();
      expect(find.text('Buscar categoría'), findsNothing);
      await type(tester, '5');
      await nextMovementStep(tester);
      await nextMovementStep(tester);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final saved = repository.saves.single;
      expect(saved['kind'], 'transfer');
      expect(saved['accountId'], 'cash');
      expect(saved['destinationAccountId'], 'bank');
      expect(saved.containsKey('categoryId'), isFalse);
    },
  );

  testWidgets(
    '"Guardar y añadir otro" clears the entry and uses a new operation',
    (tester) async {
      await open(tester);
      await fillMovement(tester, amount: '100');
      await tester.tap(find.text('Guardar y añadir otro'));
      await tester.pumpAndSettle();
      expect(find.text('Guardado. Puedes añadir otro.'), findsOneWidget);
      expect(find.text('Nuevo movimiento'), findsOneWidget);
      expect(primary(tester).onPressed, isNull);
      await fillMovement(tester, amount: '20');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saves.length, 2);
      expect(
        repository.saves[1]['operationId'],
        isNot(repository.saves[0]['operationId']),
      );
      expect(repository.saves[1]['amountMinor'], '2000');
    },
  );

  testWidgets('the amount accepts at most two decimals and one point', (
    tester,
  ) async {
    await open(tester);
    await type(tester, '1.239.');
    expect(typedInAmount(tester), '1.23');
    expect(find.text('HNL 1.23'), findsOneWidget);
    // Borrar un carácter, como la tecla de retroceso del teclado.
    await tester.enterText(amountField, '1.2');
    await tester.pump();
    expect(find.text('HNL 1.2'), findsOneWidget);
  });

  testWidgets('a failed load offers to retry instead of an empty form', (
    tester,
  ) async {
    finance.failLoad = true;
    await open(tester);
    expect(
      find.text('No pudimos cargar tus cuentas y categorías.'),
      findsOneWidget,
    );
    finance.failLoad = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('cash'), findsOneWidget);
    await type(tester, '5');
    await nextMovementStep(tester);
    expect(find.text('Comida'), findsOneWidget);
  });
}
