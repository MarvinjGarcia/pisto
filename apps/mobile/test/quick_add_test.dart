import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/accounts/account_mini_card.dart';
import 'package:money_manager/features/accounts/account_picker.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/movements/category_tiles.dart';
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
  Future<String?> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  }) async {
    saves.add(Map.of(data));
    if (saves.length == 1) {
      throw const ApiException('Datos no válidos', status: 400);
    }
    return 'saved-${saves.length}';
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

  Future<void> open(
    WidgetTester tester, {
    String? kind,
    String? account,
  }) async {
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
                kind: kind,
                account: account,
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
    expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    expect(primary(tester).onPressed, isNull);
    await type(tester, '1250');
    // La cifra se lee con su separador de miles; debajo, el día.
    expect(shownInAmount(tester), '1,250');
    expect(find.text('Hoy'), findsOneWidget);
    expect(primary(tester).onPressed, isNull, reason: 'falta la categoría');
    expect(find.text('Elige una categoría'), findsOneWidget);
    await tester.tap(find.text('Comida'));
    await tester.pump();
    expect(primary(tester).onPressed, isNotNull);
    await tester.tap(find.text('Guardar gasto'));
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
    expect(find.byKey(movementFlowScreenKey), findsNothing);
  });

  testWidgets('one screen that goes straight to the amount, nothing to read', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.text('Empieza por el importe'), findsNothing);
    expect(find.text('Elige el tipo de movimiento y la cuenta.'), findsNothing);
    // Ya no hay pasos: ni barras, ni «Continuar», ni «Atrás».
    expect(find.bySemanticsLabel(RegExp('Paso')), findsNothing);
    expect(find.text('Continuar'), findsNothing);
    expect(find.byTooltip('Atrás'), findsNothing);
    // La categoría, la fecha y la nota están en la misma pantalla.
    expect(find.byType(CategoryTiles), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    // El botón dice lo que falta en vez de quedarse apagado sin explicarlo.
    expect(find.text('Escribe el importe'), findsOneWidget);
    expect(find.text('Y otro'), findsOneWidget);
    expect(find.bySemanticsLabel('Guardar y añadir otro'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the amount is huge and only shrinks when the figure is long', (
    tester,
  ) async {
    await open(tester);
    double size() => tester.widget<TextField>(amountField).style!.fontSize!;
    // El símbolo de la moneda va en el mismo tamaño y peso que la cifra.
    TextStyle symbol() => tester.widget<Text>(find.text('L')).style!;
    await type(tester, '123456');
    expect(size(), 48);
    expect(symbol().fontSize, 48);
    expect(symbol().fontWeight, FontWeight.w800);
    await type(tester, '7');
    expect(size(), 42);
    expect(symbol().fontSize, 42);
    await type(tester, '89');
    expect(size(), 34);
  });

  testWidgets('can start as a transfer out of a given account', (tester) async {
    await open(tester, kind: 'transfer', account: 'bank');
    expect(
      tester
          .widget<Semantics>(find.byKey(movementTypeOptionKey('transfer')))
          .properties
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<Semantics>(find.byKey(accountMiniCardKey('bank')))
          .properties
          .selected,
      isTrue,
    );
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
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('¿De qué cuenta sale?'), findsOneWidget);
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
    expect(find.bySemanticsLabel('¿A qué cuenta entra?'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the chosen movement type is ink on the sliding white pill', (
    tester,
  ) async {
    await open(tester);
    final scheme = Theme.of(tester.element(find.byType(MovementTypeSelector)))
        .colorScheme;
    Color? text(String kind) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(movementTypeOptionKey(kind)),
            matching: find.byType(Text),
          ),
        )
        .style
        ?.color;
    final pill = find.descendant(
      of: find.descendant(
        of: find.byType(MovementTypeSelector),
        matching: find.byType(AnimatedAlign),
      ),
      matching: find.byType(DecoratedBox),
    );
    double pillX() => tester.getCenter(pill).dx;
    double optionX(String kind) =>
        tester.getCenter(find.byKey(movementTypeOptionKey(kind))).dx;
    expect(text('expense'), scheme.onSurface);
    expect(text('income'), scheme.onSurfaceVariant);
    expect(pillX(), closeTo(optionX('expense'), 1));
    await tester.tap(find.byKey(movementTypeOptionKey('income')));
    await tester.pumpAndSettle();
    expect(text('income'), scheme.onSurface);
    expect(text('expense'), scheme.onSurfaceVariant);
    expect(pillX(), closeTo(optionX('income'), 1));
  });

  testWidgets('selects the movement type from three pills', (tester) async {
    await open(tester);
    expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    // Registrar se abre como una hoja alta sobre la app, no como otra pantalla.
    expect(
      find.ancestor(
        of: find.byKey(movementFlowScreenKey),
        matching: find.byType(BottomSheet),
      ),
      findsOneWidget,
    );
    expect(find.byType(MovementTypeSelector), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MovementTypeSelector),
        matching: find.byType(ChoiceChip),
      ),
      findsNothing,
    );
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
    await tester.tap(find.text('Guardar gasto'));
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
      for (var i = 1; i <= 12; i++)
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
    final first = tester.getTopLeft(find.text('Cat 10'));
    final second = tester.getTopLeft(find.text('Cat 09'));
    expect(first.dy, second.dy);
    expect(first.dx, lessThan(second.dx));
    expect(find.text('Cat 08'), findsNothing);
    // Las demás, en «Todas».
    await tester.tap(find.byKey(movementCategoryAllKey));
    await tester.pumpAndSettle();
    Finder inSheet(String text) =>
        find.descendant(of: topSheet, matching: find.text(text));
    expect(inSheet('Otras categorías'), findsOneWidget);
    await tester.tap(inSheet('Otras categorías'));
    await tester.pumpAndSettle();
    expect(inSheet('Cat 08'), findsOneWidget);
    expect(inSheet('Cat 10'), findsOneWidget);
    await tester.tap(inSheet('Cat 08'));
    await tester.pumpAndSettle();
    // La elegida se ve, y las demás no se movieron de sitio (y solo queda la
    // hoja de Registrar).
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Cat 08'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Cat 10')), first);
    expect(tester.getTopLeft(find.text('Cat 09')), second);
  });

  testWidgets('search finds categories that are not among the most used', (
    tester,
  ) async {
    finance = QuickFinance([
      for (var i = 1; i <= 12; i++)
        cat('c$i', 'Cat ${i.toString().padLeft(2, '0')}'),
    ]);
    await open(tester);
    await type(tester, '5');
    await tester.tap(find.byKey(movementCategoryAllKey));
    await tester.pumpAndSettle();
    Finder inSheet(String text) =>
        find.descendant(of: topSheet, matching: find.text(text));
    await tester.tap(inSheet('Otras categorías'));
    await tester.pumpAndSettle();
    expect(find.text('Cat 12').hitTestable(), findsNothing);
    await tester.enterText(searchField, 'cat 12');
    await tester.pump();
    expect(inSheet('Cat 12'), findsOneWidget);
    expect(inSheet('Cat 01'), findsNothing);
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
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['amountMinor'], '1250');
      // Un solo aviso, que dice qué pasó y que reintentar es seguro.
      expect(find.textContaining('No sabemos si llegó'), findsOneWidget);
      expect(find.text('Respuesta incierta'), findsNothing);
      expect(find.text('Y otro'), findsNothing);
      // Bloqueado: el importe ya no se puede cambiar, ni con el teclado de la
      // hoja, que sigue en su sitio pero apagado.
      expect(tester.widget<TextField>(amountField).enabled, isFalse);
      expect(
        tester.widget<AmountKeypad>(find.byType(AmountKeypad)).onKey,
        isNull,
      );
      expect(find.byIcon(LucideIcons.pencil), findsNothing);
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
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(find.text('Datos no válidos'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
      // Se corrige en la misma pantalla y se vuelve a guardar.
      await type(tester, '5');
      await tester.tap(find.text('Guardar gasto'));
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
      await tester.tap(find.text('Transferir'));
      await tester.pumpAndSettle();
      expect(find.text('Buscar categoría'), findsNothing);
      await type(tester, '5');
      await tester.tap(find.text('Guardar transferencia'));
      await tester.pumpAndSettle();
      final saved = repository.saves.single;
      expect(saved['kind'], 'transfer');
      expect(saved['accountId'], 'cash');
      expect(saved['destinationAccountId'], 'bank');
      expect(saved.containsKey('categoryId'), isFalse);
    },
  );

  testWidgets('"Y otro" saves, clears the entry and uses a new operation', (
    tester,
  ) async {
    await open(tester);
    await fillMovement(tester, amount: '100');
    await tester.tap(find.text('Y otro'));
    await tester.pumpAndSettle();
    expect(find.text('Guardado · Gasto de L 100.00 en cash'), findsOneWidget);
    expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    expect(primary(tester).onPressed, isNull);
    await fillMovement(tester, amount: '20');
    await tester.tap(find.text('Guardar gasto'));
    await tester.pumpAndSettle();
    expect(repository.saves.length, 2);
    expect(
      repository.saves[1]['operationId'],
      isNot(repository.saves[0]['operationId']),
    );
    expect(repository.saves[1]['amountMinor'], '2000');
  });

  testWidgets('the amount accepts at most two decimals and one point', (
    tester,
  ) async {
    await open(tester);
    await type(tester, '1.239.');
    expect(typedInAmount(tester), '1.23');
    // Borrar un carácter con la tecla de retroceso del teclado de la hoja.
    await tester.tap(find.byKey(amountKeypadKey(amountKeypadDelete)));
    await tester.pump();
    expect(typedInAmount(tester), '1.2');
  });

  testWidgets(
    'the sheet keypad types the amount; the device keyboard stays shut',
    (tester) async {
      await open(tester);
      final field = tester.widget<TextField>(amountField);
      expect(field.keyboardType, TextInputType.none);
      expect(find.byType(AmountKeypad), findsOneWidget);
      // El teclado va debajo de las categorías.
      expect(
        tester.getTopLeft(find.byType(AmountKeypad)).dy,
        greaterThan(tester.getBottomLeft(find.text('Comida')).dy),
      );
      for (final key in ['4', '0', '.', '5']) {
        await tester.tap(find.byKey(amountKeypadKey(key)));
        await tester.pump();
      }
      expect(typedInAmount(tester), '40.5');
      await tester.tap(find.text('Comida'));
      await tester.pump();
      await tester.tap(find.byKey(amountKeypadKey(amountKeypadDelete)));
      await tester.tap(find.byKey(amountKeypadKey(amountKeypadDelete)));
      await tester.pump();
      expect(typedInAmount(tester), '40');
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['amountMinor'], '4000');
    },
  );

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
    expect(find.text('Comida'), findsOneWidget);
  });
}
