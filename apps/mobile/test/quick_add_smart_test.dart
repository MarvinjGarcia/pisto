import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/accounts/account_mini_card.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/movements/category_tiles.dart';
import 'package:money_manager/features/movements/movement_flow.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_saved.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'amount_helpers.dart';
import 'movements_test.dart' show FakeMovements, space;
import 'quick_add_test.dart' show cat;
import 'widget_test.dart' show FakeFinance;

Account account(
  String id,
  String name,
  int balance, {
  String kind = 'bank',
  String currency = 'HNL',
}) => Account(
  id: id,
  name: name,
  currency: currency,
  balance: BigInt.from(balance),
  included: true,
  archived: false,
  kind: kind,
);

class SmartFinance extends FakeFinance {
  List<Account> list = [
    account('cash', 'Efectivo', 50000, kind: 'cash'),
    account('bank', 'Banco', 900000),
    account('card', 'Tarjeta', -20000, kind: 'credit'),
  ];
  final List<Category> custom = [
    cat('food', 'Comida'),
    cat('fast', 'Comida rápida'),
    cat('fuel', 'Gasolina'),
    cat('salary', 'Salario', kind: 'income'),
  ];
  Map<String, Object?>? created;

  /// Guarda la categoría, pero la respuesta no llega; [down], tampoco la lista.
  bool lost = false, down = false;
  int restored = 0;

  @override
  Future<List<Account>> accounts(String id) async => List.of(list);

  @override
  Future<List<Category>> categories(String id) async {
    if (down) throw const ApiException('Sin conexión.', status: 503);
    return List.of(custom);
  }

  @override
  Future<Category> archiveCategory(
    String workspaceId,
    String id,
    bool archived,
  ) async {
    restored++;
    final old = custom.singleWhere((c) => c.id == id);
    custom.remove(old);
    custom.add(cat(id, old.name, kind: old.kind));
    return custom.last;
  }

  @override
  Future<Category> saveCategory(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async {
    created = data;
    if (lost) {
      custom.add(cat('vet', data['name']! as String));
      throw const ApiException('Sin respuesta', status: 503);
    }
    return cat('vet', data['name']! as String, kind: data['kind']! as String);
  }
}

/// Un historial a medida que puede tardar, y un guardado que puede fallar.
class SmartMovements extends FakeMovements {
  List<Map<String, dynamic>> recent = [];
  Completer<void>? gate;
  Object? error;

  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    await gate?.future;
    return MovementPage({
      'items': recent,
      'total': recent.length,
      'summary': <Object>[],
    });
  }

  @override
  Future<String?> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  }) {
    if (error case final error?) {
      saves.add(Map.of(data));
      this.error = null;
      return Future.error(error);
    }
    return super.saveMovement(workspace, data, id: id);
  }
}

Map<String, dynamic> spent(
  String category, {
  String account = 'cash',
  String note = '',
  String minor = '-1000',
}) => {
  'id': 'm-$category-$account-$note',
  'kind': 'expense',
  'category_id': category,
  'category_name': category,
  'occurred_at': '2026-10-09T12:00:00Z',
  'note': note,
  'deleted_at': null,
  'entries': [
    {
      'account_id': account,
      'account_name': account,
      'currency': 'HNL',
      'amount_minor': minor,
    },
  ],
};

void main() {
  late SmartMovements repository;
  late SmartFinance finance;
  late MemoryUsageStore usage;
  late List<SavedMovement> saved;
  bool? result;
  var closed = false;

  setUp(() {
    repository = SmartMovements();
    finance = SmartFinance();
    usage = MemoryUsageStore();
    saved = [];
    result = null;
    closed = false;
  });

  Future<void> open(
    WidgetTester tester, {
    String? kind,
    String? account,
    String? destination,
    Movement? movement,
    PrivacyController? privacy,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showQuickAdd(
                context,
                workspace: space,
                finance: finance,
                repository: repository,
                usage: usage,
                kind: kind,
                account: account,
                destination: destination,
                movement: movement,
                onSaved: saved.add,
              );
              closed = true;
            },
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      privacy == null ? app : PrivacyScope(controller: privacy, child: app),
    );
    await tester.tap(find.text('Abrir'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Finder tile(String id) => find.byKey(ValueKey('movement-category-$id'));

  /// Cuál tiene el anillo de elegida.
  String? chosenCategory(WidgetTester tester) =>
      tester.widget<CategoryTiles>(find.byType(CategoryTiles)).selected;

  String? chosenAccount(WidgetTester tester) => tester
      .widget<AccountMiniCardRow>(find.byType(AccountMiniCardRow).first)
      .selected;

  String? chosenDestination(WidgetTester tester) => tester
      .widget<AccountMiniCardRow>(
        find.byKey(const ValueKey('transfer-destinations')),
      )
      .selected;

  FilledButton primary(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton).first);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String note) async {
    await tap(tester, find.byKey(movementNoteKey));
    await tester.enterText(find.widgetWithText(TextField, 'Nota'), note);
    await tester.pumpAndSettle();
  }

  group('where a transfer goes', () {
    testWidgets('is asked, never assumed', (tester) async {
      await open(tester, kind: 'transfer');
      await typeAmount(tester, '100');
      expect(chosenDestination(tester), isNull);
      expect(find.text('Elige la cuenta de destino'), findsOneWidget);
      expect(primary(tester).onPressed, isNull);
      await tap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('transfer-destinations')),
          matching: find.byKey(accountMiniCardKey('bank')),
        ),
      );
      await tap(tester, find.text('Guardar transferencia'));
      expect(repository.saves.single['destinationAccountId'], 'bank');
    });

    testWidgets('comes chosen when only one is possible', (tester) async {
      finance.list.removeLast();
      await open(tester, kind: 'transfer');
      expect(chosenDestination(tester), 'bank');
    });

    testWidgets('is asked again if the money now comes out of it', (
      tester,
    ) async {
      await open(tester, kind: 'transfer', destination: 'bank');
      expect(chosenDestination(tester), 'bank');
      await tap(tester, find.byKey(accountMiniCardKey('bank')).first);
      expect(chosenAccount(tester), 'bank');
      expect(chosenDestination(tester), isNull);
    });
  });

  testWidgets('a round trip through Transferir keeps the category', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, tile('fuel'));
    await tap(tester, find.text('Transferir'));
    expect(find.byType(CategoryTiles), findsNothing);
    await tap(tester, find.text('Ingreso'));
    expect(chosenCategory(tester), isNull, reason: 'no es de ingresos');
    await tap(tester, find.text('Gasto'));
    expect(chosenCategory(tester), 'fuel');
  });

  testWidgets('a history that never comes does not hold the sheet', (
    tester,
  ) async {
    repository.gate = Completer();
    await open(tester, settle: false);
    // Las cuentas ya están; las categorías esperan un momento a su orden.
    expect(find.text('Efectivo'), findsOneWidget);
    expect(find.byType(CategoryTilesSkeleton), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryTilesSkeleton), findsNothing);
    await typeAmount(tester, '5');
    await tap(tester, tile('food'));
    await tap(tester, find.text('Guardar gasto'));
    expect(repository.saves, hasLength(1));
    repository.gate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the last known order shows at once and does not shuffle', (
    tester,
  ) async {
    await usage.saveTopCategories('ws', ['fuel']);
    repository
      ..gate = Completer()
      ..recent = [spent('fast'), spent('fast')];
    await open(tester, settle: false);
    expect(find.byType(CategoryTilesSkeleton), findsNothing);
    final first = tester.getTopLeft(tile('fuel'));
    expect(first.dx, lessThan(tester.getTopLeft(tile('fast')).dx));
    repository.gate!.complete();
    await tester.pumpAndSettle();
    // No cambia de lugar en la fila (de alto sí: la hoja aún estaba llegando).
    expect(tester.getTopLeft(tile('fuel')).dx, first.dx);
    // La próxima vez sale con lo que se aprendió ahora.
    expect(await usage.topCategories('ws'), ['fast']);
  });

  testWidgets('nothing moves when a category brings its notes', (tester) async {
    repository.recent = [spent('fuel', note: 'Texaco')];
    await open(tester);
    await typeAmount(tester, '5');
    Offset at(Key key) => tester.getTopLeft(find.byKey(key));
    final before = [
      at(movementDateKey),
      at(movementNoteKey),
      at(amountFieldKey),
    ];
    final fuel = tester.getTopLeft(tile('fuel'));
    await tap(tester, tile('fuel'));
    expect(find.byKey(noteSuggestionKey('Texaco')), findsOneWidget);
    expect([
      at(movementDateKey),
      at(movementNoteKey),
      at(amountFieldKey),
    ], before);
    expect(tester.getTopLeft(tile('fuel')), fuel);
  });

  group('without connection', () {
    testWidgets('one message, and trying again sends exactly the same', (
      tester,
    ) async {
      repository.error = const ApiException('Sin conexión a internet.');
      await open(tester);
      await typeAmount(tester, '75');
      await tap(tester, tile('food'));
      await tap(tester, find.text('Guardar gasto'));
      expect(find.textContaining('No sabemos si llegó'), findsOneWidget);
      expect(find.text('Sin conexión a internet.'), findsNothing);
      await tap(tester, find.text('Reintentar'));
      expect(repository.saves, hasLength(2));
      expect(repository.saves[1], repository.saves[0]);
      expect(result, isTrue);
      expect(saved.single.text, 'Gasto de L 75.00 en Efectivo');
    });

    testWidgets('leaving does not throw away what was typed without asking', (
      tester,
    ) async {
      repository.error = TimeoutException('lento');
      await open(tester);
      await typeAmount(tester, '75');
      await tap(tester, tile('food'));
      await tap(tester, find.text('Guardar gasto'));
      await tap(tester, find.byTooltip('Cerrar'));
      expect(find.text('¿Salir sin confirmar?'), findsOneWidget);
      await tap(tester, find.text('Seguir aquí'));
      expect(typedInAmount(tester), '75');
      expect(closed, isFalse);
    });
  });

  group('"Y otro" and then leaving', () {
    testWidgets('still tells what was saved, and lets it be undone', (
      tester,
    ) async {
      await open(tester);
      await typeAmount(tester, '100');
      await tap(tester, tile('food'));
      await tap(tester, find.text('Y otro'));
      expect(
        find.text('Guardado · Gasto de L 100.00 en Efectivo'),
        findsOneWidget,
      );
      await tap(tester, find.byTooltip('Cerrar'));
      expect(result, isTrue);
      expect(saved.single.text, 'Gasto de L 100.00 en Efectivo');
      expect(saved.single.id, 'saved-1');
    });

    testWidgets("with the phone's back too, and several are counted", (
      tester,
    ) async {
      await open(tester);
      for (final amount in ['100', '20']) {
        await typeAmount(tester, amount);
        await tap(tester, tile('food'));
        await tap(tester, find.text('Y otro'));
      }
      expect(find.textContaining('2 guardados · '), findsOneWidget);
      // En cuanto se escribe el siguiente, ese aviso ya no pinta nada.
      await typeAmount(tester, '7');
      expect(find.textContaining('2 guardados · '), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Descartar'));
      expect(result, isTrue);
      expect(saved.single.text, '2 movimientos guardados');
      expect(saved.single.id, isNull);
    });
  });

  group('what will be left', () {
    testWidgets('is on the chosen account, and says when it is not enough', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('L 500.00'), findsOneWidget);
      await typeAmount(tester, '120');
      expect(find.text('Quedan L 380.00'), findsOneWidget);
      await typeAmount(tester, '0');
      expect(find.text('Faltan L 700.00'), findsOneWidget);
      // Avisa, pero no impide guardar.
      await tap(tester, tile('food'));
      expect(primary(tester).onPressed, isNotNull);
      await tap(tester, find.text('Ingreso'));
      expect(find.text('Tendrá L 1,700.00'), findsOneWidget);
    });

    testWidgets('a credit card is owed, not short', (tester) async {
      await open(tester, account: 'card');
      await typeAmount(tester, '50');
      expect(find.text('Deberás L 250.00'), findsOneWidget);
    });

    testWidgets('a transfer tells both ends', (tester) async {
      await open(tester, kind: 'transfer', destination: 'bank');
      await typeAmount(tester, '100');
      expect(find.text('Quedan L 400.00'), findsOneWidget);
      expect(find.text('Tendrá L 9,100.00'), findsOneWidget);
    });

    testWidgets('when correcting, the old amount is given back first', (
      tester,
    ) async {
      await open(tester, movement: Movement(spent('food', minor: '-10000')));
      // Tenía 500 ya con el gasto de 100 descontado: sin cambios, igual.
      expect(find.text('Quedan L 500.00'), findsOneWidget);
      await tester.longPress(find.byKey(amountKeypadKey(amountKeypadDelete)));
      await typeAmount(tester, '150');
      expect(find.text('Quedan L 450.00'), findsOneWidget);
    });

    testWidgets('stays hidden with the balances', (tester) async {
      final privacy = PrivacyController()..setHideTotals(true);
      addTearDown(privacy.dispose);
      await open(tester, privacy: privacy);
      await typeAmount(tester, '120');
      expect(find.textContaining('Quedan'), findsNothing);
      expect(find.textContaining('500.00'), findsNothing);
    });
  });

  group('the account usually used with a category', () {
    setUp(() {
      repository.recent = [
        spent('fuel', account: 'card'),
        spent('fuel', account: 'card'),
        spent('fuel'),
        spent('food', account: 'card'),
      ];
    });

    testWidgets('comes chosen with it, and goes away with another', (
      tester,
    ) async {
      await open(tester);
      expect(chosenAccount(tester), 'cash');
      await tap(tester, tile('fuel'));
      expect(chosenAccount(tester), 'card');
      // Una sola vez no es costumbre.
      await tap(tester, tile('food'));
      expect(chosenAccount(tester), 'cash');
    });

    testWidgets('never replaces the one the person chose', (tester) async {
      await open(tester);
      await tap(tester, find.byKey(accountMiniCardKey('bank')));
      await tap(tester, tile('fuel'));
      expect(chosenAccount(tester), 'bank');
    });
  });

  group('the category of a note', () {
    testWidgets('comes from what it was last time, or from the words', (
      tester,
    ) async {
      repository.recent = [spent('fuel', note: 'Uno del centro')];
      await open(tester);
      await typeAmount(tester, '180');
      await write(tester, 'Burger King');
      expect(find.text('Irá a Comida rápida · sugerida'), findsOneWidget);
      expect(find.text('Guardar gasto'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Nota'),
        'uno del centro',
      );
      await tester.pumpAndSettle();
      expect(find.text('Irá a Gasolina · sugerida'), findsOneWidget);
      await tap(tester, find.byTooltip('Listo'));
      expect(chosenCategory(tester), 'fuel');
      await tap(tester, find.text('Guardar gasto'));
      expect(repository.saves.single['categoryId'], 'fuel');
    });

    testWidgets('the field stays put while suggestions come and go', (
      tester,
    ) async {
      repository.recent = [spent('fuel', note: 'Texaco norte')];
      await open(tester);
      await write(tester, 'algo');
      final field = find.widgetWithText(TextField, 'Nota');
      final place = tester.getTopLeft(field);
      await tester.enterText(field, 'texaco');
      await tester.pumpAndSettle();
      expect(find.text('Texaco norte'), findsOneWidget);
      expect(tester.getTopLeft(field), place);
    });

    testWidgets('never replaces the one the person chose', (tester) async {
      await open(tester);
      await tap(tester, tile('food'));
      await write(tester, 'Burger King');
      expect(find.textContaining('Irá a'), findsNothing);
      await tap(tester, find.byTooltip('Listo'));
      expect(chosenCategory(tester), 'food');
    });
  });

  testWidgets('a category can be created from the search, losing nothing', (
    tester,
  ) async {
    finance.custom.addAll([
      for (var i = 0; i < 9; i++) cat('more-$i', 'Otra $i'),
    ]);
    await open(tester);
    await typeAmount(tester, '300');
    await tap(tester, find.byKey(movementCategoryAllKey));
    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar categoría'),
      'veterinario',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Crear «veterinario»'));
    expect(find.text('Nueva categoría'), findsOneWidget);
    await tap(tester, find.text('Crear'));
    expect(finance.created?['name'], 'Veterinario');
    expect(finance.created?['kind'], 'expense');
    // De vuelta en la hoja, con el importe y la nueva elegida.
    expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    expect(typedInAmount(tester), '300');
    expect(chosenCategory(tester), 'vet');
    await tap(tester, find.text('Guardar gasto'));
    expect(repository.saves.single['categoryId'], 'vet');
  });

  testWidgets('with few categories, a new one is right there', (tester) async {
    await open(tester);
    expect(find.byKey(movementCategoryAllKey), findsNothing);
    await tap(tester, find.byKey(movementCategoryNewKey));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'Mascotas',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Crear'));
    expect(chosenCategory(tester), 'vet');
    // Echarse atrás no elige nada ni toca lo que había.
    await tap(tester, find.byKey(movementCategoryNewKey));
    await tap(tester, find.text('Cancelar'));
    expect(chosenCategory(tester), 'vet');
  });

  testWidgets('one created without an answer is found, not made twice', (
    tester,
  ) async {
    finance.lost = true;
    await open(tester);
    await tap(tester, find.byKey(movementCategoryNewKey));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'Mascotas',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Crear'));
    await tap(tester, find.text('Cancelar'));
    await tap(tester, find.text('Descartar'));
    expect(chosenCategory(tester), 'vet');
    expect(find.text('Mascotas'), findsWidgets);
  });

  testWidgets('without connection either, it is looked for next time', (
    tester,
  ) async {
    finance.lost = true;
    await open(tester);
    Future<void> attempt() async {
      await tap(tester, find.byKey(movementCategoryNewKey));
      await tester.enterText(
        find.widgetWithText(TextField, 'Nombre'),
        'Mascotas',
      );
      await tester.pumpAndSettle();
    }

    await attempt();
    finance.down = true;
    await tap(tester, find.text('Crear'));
    await tap(tester, find.text('Cancelar'));
    await tap(tester, find.text('Descartar'));
    expect(find.text('Mascotas'), findsNothing);
    finance.down = false;
    await attempt();
    // Ya se sabe que está: se avisa antes de hacer otra igual.
    expect(find.textContaining('Ya tienes «Mascotas»'), findsOneWidget);
  });

  testWidgets('an archived one is offered back instead of a second one', (
    tester,
  ) async {
    finance.custom.add(
      const Category(
        id: 'gym',
        name: 'Gimnasio',
        kind: 'expense',
        color: null,
        icon: 'dumbbell',
        archived: true,
      ),
    );
    await open(tester);
    await tap(tester, find.byKey(movementCategoryNewKey));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'gimnasio',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Restaurar'));
    expect(finance.restored, 1);
    expect(finance.created, isNull);
    expect(chosenCategory(tester), 'gym');
  });

  group('the keypad', () {
    TextEditingController amount(WidgetTester tester) =>
        tester.widget<TextField>(amountField).controller!;

    testWidgets('types and deletes where the cursor is', (tester) async {
      await open(tester);
      await typeAmount(tester, '1500');
      expect(shownInAmount(tester), '1,500');
      amount(tester).selection = const TextSelection.collapsed(offset: 3);
      await tester.tap(find.byKey(amountKeypadKey('9')));
      await tester.pump();
      expect(shownInAmount(tester), '15,900');
      // El cursor queda tras el 9: lo siguiente sigue desde ahí.
      await tester.tap(find.byKey(amountKeypadKey(amountKeypadDelete)));
      await tester.pump();
      expect(shownInAmount(tester), '1,500');
      expect(amount(tester).selection.baseOffset, 3);
    });

    testWidgets('replaces what is selected', (tester) async {
      await open(tester);
      await typeAmount(tester, '1500');
      amount(tester).selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 5,
      );
      await tester.tap(find.byKey(amountKeypadKey('8')));
      await tester.pump();
      expect(shownInAmount(tester), '8');
    });
  });

  group('the notice', () {
    Future<void> show(WidgetTester tester, SavedMovement saved) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showMovementSaved(
                  context,
                  saved,
                  repository: repository,
                  workspaceId: 'ws',
                  onUndone: () => closed = true,
                ),
                child: const Text('Avisar'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Avisar'));
      await tester.pumpAndSettle();
    }

    testWidgets('undoes the movement and says so', (tester) async {
      await show(tester, const SavedMovement('Gasto de L 5.00', id: 'x'));
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repository.cancellations, 1);
      expect(find.text('Movimiento anulado'), findsOneWidget);
      expect(closed, isTrue);
    });

    testWidgets('goes away by itself', (tester) async {
      await show(tester, const SavedMovement('Gasto de L 5.00', id: 'x'));
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.text('Gasto de L 5.00'), findsNothing);
      expect(repository.cancellations, 0);
    });

    testWidgets('several at once cannot be undone from it', (tester) async {
      await show(tester, const SavedMovement('3 movimientos guardados'));
      expect(find.text('Deshacer'), findsNothing);
    });
  });
}
