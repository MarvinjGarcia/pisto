import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/accounts/account_wallet.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/features/movements/movement_groups.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_row.dart';
import 'package:money_manager/features/movements/movements_preset.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'movements_test.dart' show FakeMovements, record;
import 'quick_add_test.dart' show ScriptedMovements;
import 'widget_test.dart' show FakeFinance;

const _owner = Workspace(
  id: 'ws',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);

Movement _movement(
  String id, {
  String kind = 'expense',
  bool cancelled = false,
}) => Movement(record(kind: kind, cancelled: cancelled)..['id'] = id);

void main() {
  group('day header', () {
    final day = DateTime(2026, 10, 9);

    Future<void> header(WidgetTester tester, DayGroup group) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: DayHeader(group: group)),
          ),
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

    testWidgets('names the module, then search and the type chips', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Movimientos'), findsOneWidget);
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

    testWidgets('each row names its account under the amount', (tester) async {
      await open(tester);
      // La cuenta va con su cuadrito de color bajo el importe; el subtítulo
      // ya no la repite.
      final amount = tester.getRect(
        find.text(movementAmount(Movement(record()))).first,
      );
      final account = tester.getRect(find.text('Efectivo').first);
      expect(account.top, greaterThanOrEqualTo(amount.bottom - 1));
      expect(find.text('Comida · Efectivo'), findsNothing);
      // Ya no hay píldoras de totales con su nota detrás de una «i».
      expect(find.text('Gastos L 12.50'), findsNothing);
      expect(find.byIcon(LucideIcons.info), findsNothing);
    });

    testWidgets(
      'the filters button sits inside the search and fills with ink',
      (tester) async {
        await open(tester);
        final scheme = pistoTheme(Brightness.light).colorScheme;
        Color? fill() =>
            tester.widget<Material>(find.byKey(filtersButtonKey)).color;
        expect(fill(), scheme.surfaceContainerLowest);
        // La búsqueda ocupa el ancho y el botón va dentro, a la derecha.
        final field = tester.getRect(find.byType(TextField));
        final button = tester.getRect(find.byKey(filtersButtonKey));
        expect(
          find.widgetWithText(TextField, 'Buscar: farmacia, salario…'),
          findsOneWidget,
        );
        expect(field.width, closeTo(390 - 40, 1));
        expect(button.center.dy, closeTo(field.center.dy, 1));
        expect(button.right, lessThanOrEqualTo(field.right));
        expect(button.left, greaterThan(field.center.dx));
        // La fila de chips no lleva «Filtros»: solo los tipos y las cuentas.
        expect(find.byType(ActionChip), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await open(
          tester,
          preset: MovementsPreset(kind: 'expense', from: DateTime(2026, 10)),
        );
        expect(find.byTooltip('Filtros · 1'), findsOneWidget);
        expect(fill(), scheme.onSurface);
      },
    );

    testWidgets('the accounts are chips after the types and filter the list', (
      tester,
    ) async {
      await open(tester);
      // Sin tarjeta «Todas las cuentas»: las cuentas son chips como los tipos.
      expect(find.text('Todas las cuentas'), findsNothing);
      expect(find.byType(AccountWalletCard), findsNothing);
      final account = find.byKey(const ValueKey('movements-account-ws'));
      expect(account, findsOneWidget);
      ChoiceChip chip() => tester.widget<ChoiceChip>(
        find.descendant(of: account, matching: find.byType(ChoiceChip)),
      );
      expect(chip().selected, isFalse);
      expect(
        tester.getTopLeft(account).dx,
        greaterThan(
          tester
              .getTopRight(find.widgetWithText(ChoiceChip, 'Transferencias'))
              .dx,
        ),
      );
      await tester.ensureVisible(account);
      await tester.pumpAndSettle();
      await tester.tap(account);
      await tester.pumpAndSettle();
      expect(repository.filters.last['accountId'], 'ws');
      expect(chip().selected, isTrue);
      // Tocar otra vez la elegida la suelta.
      await tester.tap(account);
      await tester.pumpAndSettle();
      expect(repository.filters.last.containsKey('accountId'), isFalse);
      expect(chip().selected, isFalse);
    });

    group('the filters sheet', () {
      Future<void> openSheet(WidgetTester tester) async {
        await open(tester);
        await tester.tap(find.byTooltip('Filtros'));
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
          DateTime(
            today.year,
            today.month,
            today.day - 29,
          ).toUtc().toIso8601String(),
        );
        expect(
          query['to'],
          DateTime(
            today.year,
            today.month,
            today.day + 1,
          ).toUtc().toIso8601String(),
        );
        expect(find.byTooltip('Filtros · 2'), findsOneWidget);
      });

      testWidgets('the chosen range is marked and "Todas" clears it', (
        tester,
      ) async {
        await openSheet(tester);
        ChoiceChip chip(String label) =>
            tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));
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

      testWidgets('account and category are tappable rows, not dropdowns', (
        tester,
      ) async {
        await openSheet(tester);
        expect(
          find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
          findsNothing,
        );
        // Etiqueta, valor actual y menú: «Todos» más cada cuenta.
        expect(find.text('Cuenta'), findsOneWidget);
        // El chip de tipo «Todos» de la pantalla y el valor de las dos filas.
        expect(find.text('Todos'), findsNWidgets(3));
        await tester.tap(find.byKey(const ValueKey('filter:Cuenta')));
        await tester.pumpAndSettle();
        final items = find.byType(PopupMenuItem<String>);
        expect(items, findsAtLeastNWidgets(2));
        await tester.tap(items.at(1));
        await tester.pumpAndSettle();
        // La fila de cuenta ya muestra la elegida: quedan el chip y la categoría.
        expect(find.text('Todos'), findsNWidgets(2));
        await tester.tap(find.text('Aplicar'));
        await tester.pumpAndSettle();
        expect(repository.filters.last['accountId'], isNotNull);
        expect(find.byTooltip('Filtros · 1'), findsOneWidget);
      });

      testWidgets('choosing «Todos» in a row clears that filter', (
        tester,
      ) async {
        await openSheet(tester);
        await tester.tap(find.byKey(const ValueKey('filter:Cuenta')));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(PopupMenuItem<String>).at(1));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('filter:Cuenta')));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(PopupMenuItem<String>).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Aplicar'));
        await tester.pumpAndSettle();
        expect(repository.filters.last.containsKey('accountId'), isFalse);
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

      // El importe se dibuja con MoneyText: el color va en la cifra (el tramo
      // del medio), con símbolo y centavos aparte.
      Color? amountColor(WidgetTester tester) {
        final text = tester.widget<Text>(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.textContaining('L 12.50'),
          ),
        );
        final spans = (text.textSpan! as TextSpan).children!;
        return spans
            .whereType<TextSpan>()
            .firstWhere((span) => span.text == '12')
            .style
            ?.color;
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

      testWidgets('one main action; cancelling is a quiet red text button', (
        tester,
      ) async {
        await openDetail(tester);
        expect(find.widgetWithText(FilledButton, 'Corregir'), findsOneWidget);
        // Un solo botón con relleno: Anular y Cambios son botones de texto.
        expect(find.byType(FilledButton), findsOneWidget);
        expect(find.byType(OutlinedButton), findsNothing);
        final cancel = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Anular'),
        );
        final scheme = pistoTheme(Brightness.light).colorScheme;
        expect(cancel.style?.foregroundColor?.resolve({}), scheme.error);
        expect(find.text('Cambios'), findsOneWidget);
      });

      testWidgets('the lines sit flat on the sheet, in no grey card', (
        tester,
      ) async {
        await openDetail(tester);
        final sheet = find.byType(BottomSheet);
        // Antes la tabla de datos iba en una caja gris de esquinas redondeadas.
        expect(
          find.descendant(
            of: sheet,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration as BoxDecoration).borderRadius != null &&
                  (widget.decoration as BoxDecoration).color != null &&
                  widget.child is Column,
            ),
          ),
          findsNothing,
        );
        expect(find.text('Fecha'), findsOneWidget);
        expect(find.byType(Divider), findsAtLeastNWidgets(3));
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
