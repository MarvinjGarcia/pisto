import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';
import 'package:money_manager/features/movements/movement_account_picker.dart';
import 'package:money_manager/features/accounts/account_picker.dart';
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
    final fonts = FontLoader('Figtree');
    fonts.addFont(rootBundle.load('assets/fonts/Figtree-Regular.ttf'));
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
      'three uncluttered steps in ${brightness.name}, including keyboard',
      (tester) async {
        await open(tester, brightness: brightness);
        await tester.tap(find.text('Efectivo').first);
        await tester.pumpAndSettle();
        await capture(tester, '${brightness.name}-accounts');
        await tester.tap(find.byKey(accountPickerOptionKey('cash')));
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
        await nextMovementStep(tester);
        expect(find.byKey(amountFieldKey), findsNothing);
        expect(find.text('Hoy'), findsNothing);
        await tester.tap(find.text('Comida'));
        await tester.pumpAndSettle();
        await capture(tester, '${brightness.name}-2');
        await tester.tap(find.text('Comida y bebida'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Café'));
        await capture(tester, '${brightness.name}-groups');
        await nextMovementStep(tester);
        expect(find.text('Buscar categoría'), findsNothing);
        await capture(tester, '${brightness.name}-3');
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(repository.saves.single['amountMinor'], '125000');
      },
    );
  }

  testWidgets('system back retains amount, category, date and note', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await fillMovement(tester, amount: '25');
    await tester.ensureVisible(find.text('Ayer'));
    await tester.tap(find.text('Ayer'));
    await tester.ensureVisible(find.text('Añadir nota'));
    await tester.tap(find.text('Añadir nota'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nota'), 'Almuerzo');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Buscar categoría'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('movement-category-food')))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      ui.Tristate.isTrue,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(typedInAmount(tester), '25');
    await nextMovementStep(tester);
    await nextMovementStep(tester);
    // La nota sigue escrita en su campo (el historial del servidor también la
    // ofrece como sugerencia, de ahí que se busque en el campo y no en todo).
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Nota'))
          .controller!
          .text,
      'Almuerzo',
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Ayer'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repository.saves.single['note'], 'Almuerzo');
    semantics.dispose();
  });

  testWidgets('changing type clears the incompatible category', (tester) async {
    await open(tester);
    await fillMovement(tester);
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ingreso'));
    await tester.pump();
    await nextMovementStep(tester);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.text('Comida'), findsNothing);
    await tester.tap(find.text('Salario'));
    await tester.pump();
    await nextMovementStep(tester);
    await tester.tap(find.text('Guardar'));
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
      await tester.tap(find.text('Efectivo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(accountPickerOptionKey('usd')));
      await tester.pumpAndSettle();
      await nextMovementStep(tester);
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
    await typeAmount(tester, '20');
    await nextMovementStep(tester);
    expect(find.byType(MovementAccountPicker), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byKey(movementAccountOptionKey('bank')), findsOneWidget);
    await tester.tap(find.byKey(movementAccountOptionKey('bank')));
    await nextMovementStep(tester);
    expect(find.text('Cuenta de ahorro'), findsOneWidget);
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
    await nextMovementStep(tester);
    await tester.ensureVisible(find.text('Comida'));
    await tester.tap(find.text('Comida'));
    await tester.pump();
    await nextMovementStep(tester);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repository.saves, hasLength(1));
  });
}
