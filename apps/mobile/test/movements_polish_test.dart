import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/features/movements/movement_groups.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_row.dart';
import 'package:money_manager/features/movements/movements_preset.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movements_test.dart' show FakeMovements, record;
import 'quick_add_test.dart' show ScriptedMovements;
import 'widget_test.dart' show FakeFinance;

const _owner = Workspace(
  id: 'ws',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);

Movement _movement(String id, {String kind = 'expense', bool cancelled = false}) =>
    Movement(record(kind: kind, cancelled: cancelled)..['id'] = id);

void main() {
  group('day header', () {
    final day = DateTime(2026, 10, 9);

    Future<void> header(WidgetTester tester, DayGroup group) => tester.pumpWidget(
      MaterialApp(home: Scaffold(body: DayHeader(group: group))),
    );

    test('counts only active income and expenses', () {
      final group = DayGroup(day, [
        _movement('a'),
        _movement('b', kind: 'income'),
        _movement('c', kind: 'transfer'),
        _movement('d', cancelled: true),
      ]);
      expect(group.countedMovements, 2);
    });

    testWidgets('a single movement does not repeat its amount as the net', (
      tester,
    ) async {
      await header(tester, DayGroup(day, [_movement('a')]));
      expect(find.textContaining('L 12.50'), findsNothing);
    });

    testWidgets('a day with several movements shows its net', (tester) async {
      await header(tester, DayGroup(day, [_movement('a'), _movement('b')]));
      expect(find.text('−L 25.00'), findsOneWidget);
    });
  });

  group('the list header', () {
    late FakeMovements repository;
    setUp(() => repository = FakeMovements());

    Future<void> open(
      WidgetTester tester, {
      MovementRepository? movements,
      MovementsPreset? preset,
      Workspace workspace = _owner,
    }) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(
            body: MovementsScreen(
              workspace: workspace,
              finance: FakeFinance(),
              repository: movements ?? repository,
              showCreateButton: false,
              preset: preset,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('has no big title; search and the type chips come first', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Movimientos'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Todos'), findsOneWidget);
    });

    testWidgets('the type chips show the selection without a checkmark', (
      tester,
    ) async {
      await open(tester);
      for (final label in ['Todos', 'Gastos', 'Ingresos', 'Transferencias']) {
        final chip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, label),
        );
        expect(chip.showCheckmark, isFalse, reason: label);
      }
    });

    testWidgets('the totals are one line and the note is behind the i', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Gastos L 12.50'), findsOneWidget);
      expect(find.textContaining('excluyen apertura'), findsNothing);
      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();
      expect(find.textContaining('excluyen apertura'), findsOneWidget);
    });

    testWidgets('the filters chip is tinted while filters are on', (
      tester,
    ) async {
      await open(tester);
      ActionChip chip() => tester.widget<ActionChip>(find.byType(ActionChip));
      expect(chip().backgroundColor, isNull);
      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        preset: MovementsPreset(kind: 'expense', from: DateTime(2026, 10)),
      );
      expect(find.text('Filtros · 1'), findsOneWidget);
      expect(
        chip().backgroundColor,
        pistoTheme(Brightness.light).colorScheme.primaryContainer,
      );
    });

    group('the filters sheet', () {
      Future<void> openSheet(WidgetTester tester) async {
        await open(tester);
        await tester.tap(find.text('Filtros'));
        await tester.pumpAndSettle();
      }

      testWidgets('offers quick date ranges', (tester) async {
        await openSheet(tester);
        for (final label in [
          'Todas',
          'Hoy',
          'Esta semana',
          'Este mes',
          '30 días',
          'Otro rango…',
        ]) {
          expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
        }
        expect(find.byType(Checkbox), findsNothing);
        expect(find.byType(SwitchListTile), findsOneWidget);
      });

      testWidgets('a quick range filters from its first day to today', (
        tester,
      ) async {
        await openSheet(tester);
        await tester.tap(find.widgetWithText(ChoiceChip, '30 días'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Aplicar'));
        await tester.pumpAndSettle();
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final query = repository.filters.last;
        expect(
          query['from'],
          DateTime(today.year, today.month, today.day - 29)
              .toUtc()
              .toIso8601String(),
        );
        expect(
          query['to'],
          DateTime(today.year, today.month, today.day + 1)
              .toUtc()
              .toIso8601String(),
        );
        expect(find.text('Filtros · 2'), findsOneWidget);
      });

      testWidgets('the chosen range is marked and "Todas" clears it', (
        tester,
      ) async {
        await openSheet(tester);
        ChoiceChip chip(String label) => tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, label),
        );
        expect(chip('Todas').selected, isTrue);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Hoy'));
        await tester.pumpAndSettle();
        expect(chip('Hoy').selected, isTrue);
        expect(chip('Todas').selected, isFalse);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Todas'));
        await tester.pumpAndSettle();
        expect(chip('Todas').selected, isTrue);
        expect(chip('Hoy').selected, isFalse);
      });

      testWidgets('your own range is only named once it is the chosen one', (
        tester,
      ) async {
        await openSheet(tester);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Este mes'));
        await tester.pumpAndSettle();
        // Elegir un rango rápido no convierte «Otro rango…» en una fecha.
        final other = find.widgetWithText(ChoiceChip, 'Otro rango…');
        expect(other, findsOneWidget);
        expect(tester.widget<ChoiceChip>(other).selected, isFalse);
      });

      testWidgets('cancelled movements are a switch', (tester) async {
        await openSheet(tester);
        await tester.tap(find.byType(SwitchListTile));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Aplicar'));
        await tester.pumpAndSettle();
        expect(repository.filters.last['includeCancelled'], 'true');
      });
    });

    group('the detail sheet', () {
      Future<void> openDetail(
        WidgetTester tester, {
        String kind = 'expense',
        Workspace workspace = _owner,
      }) async {
        await open(
          tester,
          movements: ScriptedMovements([record(kind: kind)]),
          workspace: workspace,
        );
        await tester.tap(find.text('Almuerzo').first);
        await tester.pumpAndSettle();
      }

      Color? amountColor(WidgetTester tester) {
        final text = tester.widget<Text>(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.textContaining('L 12.50'),
          ),
        );
        return text.style?.color;
      }

      testWidgets('income is green and an expense keeps the ink', (
        tester,
      ) async {
        await openDetail(tester, kind: 'income');
        expect(amountColor(tester), PistoColors.light.income);
        await tester.pumpWidget(const SizedBox());
        await openDetail(tester);
        expect(
          amountColor(tester),
          pistoTheme(Brightness.light).colorScheme.onSurface,
        );
      });

      testWidgets('the note is not repeated when it is already the title', (
        tester,
      ) async {
        await openDetail(tester);
        expect(find.text('Almuerzo'), findsNWidgets(2)); // fila y título
        expect(find.text('Nota'), findsNothing);
        expect(find.text('Fecha'), findsOneWidget);
      });

      testWidgets('one main action; cancelling is secondary and in red', (
        tester,
      ) async {
        await openDetail(tester);
        expect(find.widgetWithText(FilledButton, 'Corregir'), findsOneWidget);
        final cancel = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Anular'),
        );
        final scheme = pistoTheme(Brightness.light).colorScheme;
        expect(
          cancel.style?.foregroundColor?.resolve({}),
          scheme.error,
        );
        expect(find.text('Cambios'), findsOneWidget);
      });

      testWidgets('a viewer only sees the history', (tester) async {
        await openDetail(
          tester,
          workspace: const Workspace(
            id: 'ws',
            name: 'Personal',
            currency: 'HNL',
            role: 'viewer',
          ),
        );
        expect(find.text('Corregir'), findsNothing);
        expect(find.text('Anular'), findsNothing);
        expect(find.text('Cambios'), findsOneWidget);
      });
    });
  });
}
