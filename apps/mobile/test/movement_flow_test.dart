import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/movements/movement_category_picker.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';
import 'package:money_manager/features/accounts/account_mini_card.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'amount_helpers.dart';
import 'movements_test.dart' show FakeMovements, space;
import 'quick_add_test.dart' show QuickFinance, cat;

class FlowFinance extends QuickFinance {
  FlowFinance({this.empty = false})
    : super([
        cat('food', 'Comida'),
        cat('transport', 'Transporte'),
        cat('home', 'Hogar'),
        cat('health', 'Salud'),
        cat('coffee', 'Café'),
        cat('pizza', 'Comida rápida'),
        cat('market', 'Supermercado'),
        cat('shopping', 'Compras'),
        cat('leisure', 'Ocio'),
        cat('services', 'Servicios'),
        cat('salary', 'Salario', kind: 'income'),
      ]);
  final bool empty;
  @override
  Future<List<Account>> accounts(String id) async => empty
      ? []
      : [
          for (final (id, name, currency, kind) in [
            ('cash', 'Efectivo', 'HNL', 'cash'),
            ('bank', 'Cuenta de ahorro', 'HNL', 'bank'),
            ('usd', 'Dólares', 'USD', 'other'),
          ])
            Account(
              id: id,
              name: name,
              currency: currency,
              balance: BigInt.zero,
              included: true,
              archived: false,
              kind: kind,
            ),
        ];
}

void main() {
  const canvas = ValueKey('flow-canvas');
  late FakeMovements repository;

  setUpAll(() async {
    final fonts = FontLoader('Gabarito');
    fonts.addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
    await fonts.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  setUp(() => repository = FakeMovements());

  Future<void> open(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    double scale = 1,
    bool empty = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: canvas,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: pistoTheme(brightness),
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
                    finance: FlowFinance(empty: empty),
                    repository: repository,
                  ),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    const directory = String.fromEnvironment('FLOW_CAPTURES');
    if (directory.isEmpty) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(canvas),
      );
      final picture = await boundary.toImage();
      final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File('$directory/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      picture.dispose();
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'one uncluttered screen in ${brightness.name}, including keyboard',
      (tester) async {
        await open(tester, brightness: brightness);
        await tester.tap(find.byKey(accountMiniCardKey('cash')));
        await tester.pumpAndSettle();
        await typeAmount(tester, '1250');
        await capture(tester, '${brightness.name}-1');
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(find.byType(FilledButton)).dy,
          lessThanOrEqualTo(544),
        );
        expect(
          tester.getBottomLeft(amountField).dy,
          lessThan(tester.getTopLeft(find.byType(FilledButton)).dy),
        );
        await capture(tester, '${brightness.name}-keyboard');
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        // Todo en la misma pantalla: el importe, la categoría y la fecha.
        expect(find.byKey(amountFieldKey), findsOneWidget);
        expect(find.text('Hoy'), findsOneWidget);
        await tester.tap(find.text('Comida'));
        await tester.pumpAndSettle();
        await capture(tester, '${brightness.name}-2');
        // «Todas» abre el selector completo, con búsqueda y grupos.
        await tester.tap(find.byKey(movementCategoryAllKey));
        await tester.pumpAndSettle();
        final sheet = topSheet;
        expect(
          find.descendant(of: sheet, matching: find.text('Buscar categoría')),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(of: sheet, matching: find.text('Comida y bebida')),
        );
        await tester.pumpAndSettle();
        final coffee = find.descendant(of: sheet, matching: find.text('Café'));
        await tester.ensureVisible(coffee);
        await capture(tester, '${brightness.name}-groups');
        await tester.tap(coffee);
        await tester.pumpAndSettle();
        // Solo queda la hoja de Registrar.
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Guardar gasto'));
        await tester.pumpAndSettle();
        expect(repository.saves.single['amountMinor'], '125000');
        expect(repository.saves.single['categoryId'], 'coffee');
      },
    );
  }

  testWidgets('amount, category, date and note on the same screen', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await fillMovement(tester, amount: '25');
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('movement-category-food')))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      ui.Tristate.isTrue,
    );
    await tester.ensureVisible(find.text('Ayer'));
    await tester.tap(find.text('Ayer'));
    await tester.ensureVisible(find.text('Añadir nota'));
    await tester.tap(find.text('Añadir nota'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nota'), 'Almuerzo');
    await tester.pump();
    expect(typedInAmount(tester), '25');
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Ayer'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Guardar gasto'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['note'], 'Almuerzo');
    expect(repository.saves.single['amountMinor'], '2500');
    semantics.dispose();
  });

  testWidgets('changing type clears the incompatible category', (tester) async {
    await open(tester);
    await fillMovement(tester);
    await tester.ensureVisible(find.text('Efectivo'));
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    // El teclado de la hoja empujó el tipo hacia arriba: se vuelve a él.
    await tester.ensureVisible(find.text('Ingreso'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ingreso'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.text('Comida'), findsNothing);
    await tester.ensureVisible(find.text('Salario'));
    await tester.tap(find.text('Salario'));
    await tester.pump();
    await tester.tap(find.text('Guardar ingreso'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['kind'], 'income');
    expect(repository.saves.single['categoryId'], 'salary');
  });

  testWidgets(
    'transfer cannot proceed without another account in that currency',
    (tester) async {
      await open(tester);
      await tester.tap(find.text('Transferencia'));
      await tester.pump();
      await typeAmount(tester, '20');
      await tester.tap(find.byKey(accountMiniCardKey('usd')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Necesitas otra cuenta activa en USD para hacer esta transferencia.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(repository.saves, isEmpty);
    },
  );

  testWidgets('transfer destinations are visible cards, not another sheet', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Transferencia'));
    await tester.pumpAndSettle();
    await typeAmount(tester, '20');
    final destinations = find.byKey(const ValueKey('transfer-destinations'));
    expect(find.text('¿A qué cuenta va?'), findsOneWidget);
    // Ninguna hoja más encima de la de Registrar.
    expect(find.byType(BottomSheet), findsOneWidget);
    final bank = find.descendant(
      of: destinations,
      matching: find.byKey(accountMiniCardKey('bank')),
    );
    expect(bank, findsOneWidget);
    await tester.ensureVisible(bank);
    await tester.tap(bank);
    await tester.pump();
    await tester.tap(find.text('Guardar transferencia'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['kind'], 'transfer');
    expect(repository.saves.single['destinationAccountId'], 'bank');
  });

  testWidgets('no accounts explains how to continue', (tester) async {
    await open(tester, empty: true);
    await typeAmount(tester, '20');
    expect(find.textContaining('Necesitas una cuenta activa.'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('large text keeps the actions reachable without overflow', (
    tester,
  ) async {
    await open(tester, scale: 2);
    await typeAmount(tester, '99');
    await tester.ensureVisible(find.text('Comida'));
    await tester.tap(find.text('Comida'));
    await tester.pump();
    await tester.tap(find.text('Guardar gasto'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repository.saves, hasLength(1));
  });
}
