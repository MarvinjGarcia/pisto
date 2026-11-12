import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/catalog_controller.dart';
import 'package:money_manager/core/money.dart';
import 'package:money_manager/core/widgets/info_tip.dart';
import 'package:money_manager/core/operation_id.dart';
import 'package:money_manager/features/accounts/account_form.dart';
import 'package:money_manager/features/accounts/accounts_screen.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_form.dart';
import 'package:money_manager/features/categories/categories_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'widget_test.dart' show FakeFinance;

const workspace = Workspace(
  id: 'ws',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);
const viewer = Workspace(
  id: 'ws',
  name: 'Personal',
  currency: 'HNL',
  role: 'viewer',
);

class CatalogFake extends FakeFinance {
  final accountRows = <Account>[];
  final categoryRows = <Category>[];
  final writes =
      <
        ({
          String module,
          String workspace,
          String? id,
          Map<String, Object?> body,
        })
      >[];
  int archives = 0;
  bool uncertain = false;
  @override
  Future<List<Account>> accounts(String workspaceId) async =>
      List.of(accountRows);
  @override
  Future<List<Category>> categories(String workspaceId) async =>
      List.of(categoryRows);
  @override
  Future<Account> saveAccount(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async {
    writes.add((
      module: 'accounts',
      workspace: workspaceId,
      id: id,
      body: Map.of(data),
    ));
    final key = id ?? data['operationId'] as String;
    final old = accountRows.where((a) => a.id == key).firstOrNull;
    final account = Account(
      id: key,
      name: data['name'] as String,
      kind: data['kind'] as String,
      currency: old?.currency ?? data['currency'] as String,
      balance:
          old?.balance ?? BigInt.parse(data['openingBalanceMinor'] as String),
      included: data['includeInTotal'] as bool,
      archived: false,
      color: data['color'] as String? ?? old?.color,
      icon: data['icon'] as String? ?? old?.icon,
      cardDesign: data['cardDesign'] as String? ?? old?.cardDesign ?? 'plain',
    );
    accountRows.removeWhere((a) => a.id == key);
    accountRows.add(account);
    if (uncertain) {
      uncertain = false;
      throw const ApiException('Sin respuesta', status: 503);
    }
    return account;
  }

  @override
  Future<Category> saveCategory(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async {
    writes.add((
      module: 'categories',
      workspace: workspaceId,
      id: id,
      body: Map.of(data),
    ));
    final key = id ?? data['operationId'] as String;
    final old = categoryRows.where((c) => c.id == key).firstOrNull;
    final category = Category(
      id: key,
      name: data['name'] as String,
      kind: old?.kind ?? data['kind'] as String,
      color: data['color'] as String,
      icon: data['icon'] as String,
      archived: false,
    );
    categoryRows.removeWhere((c) => c.id == key);
    categoryRows.add(category);
    if (uncertain) {
      uncertain = false;
      throw const ApiException('Sin respuesta', status: 503);
    }
    return category;
  }

  @override
  Future<Account> archiveAccount(
    String workspaceId,
    String id,
    bool archived,
  ) async {
    archives++;
    final old = accountRows.singleWhere((a) => a.id == id);
    final result = Account(
      id: id,
      name: old.name,
      currency: old.currency,
      kind: old.kind,
      balance: old.balance,
      included: old.included,
      archived: archived,
    );
    accountRows.remove(old);
    accountRows.add(result);
    return result;
  }

  @override
  Future<Category> archiveCategory(
    String workspaceId,
    String id,
    bool archived,
  ) async {
    archives++;
    final old = categoryRows.singleWhere((c) => c.id == id);
    final result = Category(
      id: id,
      name: old.name,
      kind: old.kind,
      color: old.color,
      icon: old.icon,
      archived: archived,
    );
    categoryRows.remove(old);
    categoryRows.add(result);
    return result;
  }
}

/// Abre el menú de acciones de una fila (cuenta o categoría) por su nombre.
Future<void> openMenu(WidgetTester tester, String name) async {
  await tester.tap(find.byTooltip('Acciones de $name'));
  await tester.pumpAndSettle();
}

Future<void> showForm(WidgetTester tester, Widget form) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => form is AccountForm
                ? showAccountEditor(
                    context,
                    workspace: form.workspace,
                    repository: form.repository,
                    account: form.account,
                  )
                : showDialog<void>(context: context, builder: (_) => form),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'signed minor amounts remain exact and operation IDs are unique UUID v4',
    () {
      expect(parseAmountMinor('-12,34'), '-1234');
      expect(parseAmountMinor('0001.2'), '120');
      expect(parseAmountMinor('90071992547409.91'), '9007199254740991');
      for (final input in [
        '1,000.00',
        '1.001',
        'NaN',
        '1e5',
        '90071992547409.92',
        '',
      ]) {
        expect(() => parseAmountMinor(input), throwsFormatException);
      }
      final ids = List.generate(30, (_) => operationId());
      expect(ids.toSet().length, 30);
      expect(
        ids.every(
          (id) => RegExp(
            r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
          ).hasMatch(id),
        ),
        true,
      );
    },
  );
  test(
    'disposed catalog ignores late reads and concurrent mutations are blocked',
    () async {
      final read = Completer<List<int>>();
      final controller = CatalogController<int>(() => read.future);
      final pending = controller.load();
      controller.dispose();
      read.complete([1]);
      await pending;
      final active = CatalogController<int>(() async => [1]);
      await active.load();
      final write = Completer<void>();
      final first = active.mutate(() => write.future);
      expect(
        await active.mutate(() async => fail('duplicate mutation')),
        false,
      );
      write.complete();
      expect(await first, true);
      active.dispose();
    },
  );
  testWidgets(
    'account form validates signed opening balance and saves canonical creation data',
    (tester) async {
      final repository = CatalogFake();
      await showForm(
        tester,
        AccountForm(workspace: workspace, repository: repository),
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.writes, isEmpty);
      await tester.enterText(find.byType(TextFormField).at(0), ' Cash ');
      await tester.enterText(find.byType(TextFormField).at(1), '-12.34');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(
        repository.writes.single.body,
        containsPair('openingBalanceMinor', '-1234'),
      );
      expect(repository.writes.single.body, containsPair('name', 'Cash'));
      expect(repository.writes.single.workspace, 'ws');
      expect(repository.accountRows.single.balance, BigInt.from(-1234));
      expect(find.byType(AccountForm), findsNothing);
    },
  );
  testWidgets(
    'account edit never sends currency, opening amount or creation ID',
    (tester) async {
      final repository = CatalogFake();
      final account = Account(
        id: 'a',
        name: 'Cash',
        currency: 'USD',
        kind: 'bank',
        balance: BigInt.from(700),
        included: true,
        archived: false,
      );
      repository.accountRows.add(account);
      await showForm(
        tester,
        AccountForm(
          workspace: workspace,
          repository: repository,
          account: account,
        ),
      );
      expect(find.byType(TextFormField), findsNWidgets(2));
      await tester.enterText(find.byType(TextFormField).first, 'Renamed');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.writes.single.id, 'a');
      expect(repository.writes.single.body.keys.toSet(), {
        'name',
        'kind',
        'icon',
        'color',
        'cardDesign',
        'includeInTotal',
      });
      expect(repository.accountRows.single.currency, 'USD');
      expect(repository.accountRows.single.balance, BigInt.from(700));
    },
  );
  testWidgets(
    'uncertain account creation freezes payload and reuses ID without duplication',
    (tester) async {
      final repository = CatalogFake()..uncertain = true;
      await showForm(
        tester,
        AccountForm(workspace: workspace, repository: repository),
      );
      await tester.enterText(find.byType(TextFormField).first, 'Cash');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
        false,
      );
      await tester.tap(find.text('Reintentar guardado'));
      await tester.pumpAndSettle();
      expect(repository.writes[0].body, repository.writes[1].body);
      expect(repository.accountRows.length, 1);
    },
  );
  testWidgets(
    'account archive requires confirmation and restore preserves balance',
    (tester) async {
      final repository = CatalogFake();
      repository.accountRows.add(
        Account(
          id: 'a',
          name: 'Cash',
          currency: 'HNL',
          balance: BigInt.from(2500),
          included: true,
          archived: false,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountsScreen(repository: repository, workspace: workspace),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // El saldo se lee con símbolo y la cuenta ofrece Editar y Archivar.
      expect(find.text('L 25.00'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Archivar cuenta'), 200);
      expect(find.text('Editar cuenta'), findsOneWidget);
      await tester.tap(find.text('Archivar cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repository.archives, 0);
      await tester.scrollUntilVisible(find.text('Archivar cuenta'), 200);
      await tester.tap(find.text('Archivar cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Archivar'));
      await tester.pumpAndSettle();
      expect(repository.archives, 1);
      // Archivada: desaparece de la lista activa y se ve con el filtro.
      expect(find.text('Cash'), findsNothing);
      await tester.tap(find.widgetWithText(FilterChip, 'Archivadas'));
      await tester.pumpAndSettle();
      expect(find.text('Cash'), findsOneWidget);
      await openMenu(tester, 'Cash');
      expect(find.text('Editar'), findsNothing);
      await tester.tap(find.text('Restaurar'));
      await tester.pumpAndSettle();
      expect(repository.accountRows.single.archived, false);
      expect(repository.accountRows.single.balance, BigInt.from(2500));
    },
  );
  testWidgets('new account and category are a round +, not a full-width bar', (
    tester,
  ) async {
    final repository = CatalogFake();
    repository.accountRows.add(
      Account(
        id: 'a',
        name: 'Cash',
        currency: 'HNL',
        balance: BigInt.from(2500),
        included: true,
        archived: false,
      ),
    );
    final screens = <(Widget, String, String)>[
      (
        AccountsScreen(repository: repository, workspace: workspace),
        'Nueva cuenta',
        'Cuentas',
      ),
      (
        CategoriesScreen(repository: repository, workspace: workspace),
        'Nueva categoría',
        'Categorías',
      ),
    ];
    for (final (screen, tooltip, title) in screens) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: screen)));
      await tester.pumpAndSettle();
      final add = find.byTooltip(tooltip);
      expect(add, findsOneWidget);
      // Un botón redondo, no una barra de lado a lado, y a la altura del título.
      expect(tester.getSize(add).width, lessThanOrEqualTo(56));
      // Ni rastro de la barra con texto de antes.
      expect(find.widgetWithText(FilledButton, tooltip), findsNothing);
      expect(
        (tester.getCenter(add).dy - tester.getCenter(find.text(title)).dy)
            .abs(),
        lessThan(40),
      );
    }
  });

  testWidgets('the archive note lives behind an i, not in a fixed paragraph', (
    tester,
  ) async {
    final repository = CatalogFake();
    repository.accountRows.add(
      Account(
        id: 'a',
        name: 'Cash',
        currency: 'HNL',
        balance: BigInt.from(2500),
        included: true,
        archived: false,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountsScreen(repository: repository, workspace: workspace),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Archivar conserva'), findsNothing);
    await tester.tap(find.byType(InfoTip));
    await tester.pumpAndSettle();
    expect(find.textContaining('Archivar conserva'), findsOneWidget);
  });

  testWidgets('viewer and unknown roles have no write controls', (
    tester,
  ) async {
    final repository = CatalogFake();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountsScreen(repository: repository, workspace: viewer),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Nueva cuenta'), findsNothing);
    expect(find.textContaining('Solo lectura'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CategoriesScreen(repository: repository, workspace: viewer),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Nueva categoría'), findsNothing);
    expect(
      const Workspace(
        id: 'x',
        name: 'x',
        currency: 'HNL',
        role: 'unknown',
      ).canWrite,
      false,
    );
  });
  testWidgets(
    'category form proposes icon and colour from the name and retries with identical data',
    (tester) async {
      final repository = CatalogFake()..uncertain = true;
      await showForm(
        tester,
        CategoryForm(workspace: workspace, repository: repository),
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.writes, isEmpty);
      expect(
        find.text('Escribe un nombre de 1 a 100 caracteres.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextFormField).first, 'Gasolina');
      await tester.pump();
      expect(find.text('Combustible'), findsOneWidget);
      expect(find.text('Color · Azul'), findsOneWidget);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reintentar guardado'));
      await tester.pumpAndSettle();
      expect(repository.writes[0].body, repository.writes[1].body);
      expect(repository.writes[0].body['icon'], 'fuel');
      expect(repository.writes[0].body['color'], '#2f6fb3');
      expect(repository.writes[0].body['kind'], 'expense');
      expect(repository.categoryRows.length, 1);
      final category = repository.categoryRows.single;
      await showForm(
        tester,
        CategoryForm(
          workspace: workspace,
          repository: repository,
          category: category,
        ),
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.writes.last.body.keys.toSet(), {
        'name',
        'color',
        'icon',
      });
      expect(repository.writes.last.id, category.id);
    },
  );
  testWidgets('category filters, confirmation and restoration preserve type', (
    tester,
  ) async {
    final repository = CatalogFake();
    repository.categoryRows.addAll([
      const Category(
        id: 'food',
        name: 'Food',
        kind: 'expense',
        color: '#6366f1',
        icon: 'utensils',
        archived: false,
      ),
      const Category(
        id: 'salary',
        name: 'Salary',
        kind: 'income',
        color: '#18864b',
        icon: 'banknote',
        archived: false,
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CategoriesScreen(repository: repository, workspace: workspace),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Salary'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Gastos'));
    await tester.pumpAndSettle();
    expect(find.text('Salary'), findsNothing);
    expect(find.text('Food'), findsOneWidget);
    await openMenu(tester, 'Food');
    await tester.tap(find.text('Archivar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Archivar'));
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'Archivadas'));
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsOneWidget);
    await openMenu(tester, 'Food');
    expect(find.text('Editar'), findsNothing);
    await tester.tap(find.text('Restaurar'));
    await tester.pumpAndSettle();
    expect(
      repository.categoryRows.singleWhere((c) => c.id == 'food').kind,
      'expense',
    );
    expect(repository.archives, 2);
  });
}
