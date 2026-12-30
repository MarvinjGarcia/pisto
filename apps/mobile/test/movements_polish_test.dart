import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/format.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/features/accounts/account_picker.dart';
import 'package:money_manager/features/accounts/account_wallet.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/features/movements/movement_category_picker.dart';
import 'package:money_manager/features/movements/movement_filters.dart';
import 'package:money_manager/features/movements/movement_groups.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_row.dart';
import 'package:money_manager/features/movements/movement_totals.dart';
import 'package:money_manager/features/movements/movements_preset.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'movement_filter_helpers.dart';
import 'movements_test.dart' show FakeMovements, record;
import 'quick_add_test.dart' show QuickFinance, ScriptedMovements, cat;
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
      FinanceRepository? finance,
      PrivacyController? privacy,
    }) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          builder: privacy == null
              ? null
              : (_, child) => PrivacyScope(controller: privacy, child: child!),
          home: Scaffold(
            body: MovementsScreen(
              workspace: workspace,
              finance: finance ?? FakeFinance(),
              repository: movements ?? repository,
              showCreateButton: false,
              preset: preset,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('is one row of filters and a line of totals, not a stack', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Movimientos'), findsOneWidget);
      // La lupa y los filtros, todos a la misma altura.
      final search = tester.getRect(find.byKey(movementSearchKey));
      expect(search.left, closeTo(20, 1));
      for (final name in ['tipo', 'fecha', 'cuenta', 'categoría']) {
        final pill = tester.getRect(find.byKey(movementFilterKey(name)));
        expect(pill.center.dy, closeTo(search.center.dy, .5), reason: name);
      }
      // El campo no ocupa sitio hasta que se busca.
      expect(find.byType(TextField), findsNothing);
      final day = tester.getRect(find.byType(DayHeader).first);
      expect(day.top - search.bottom, lessThan(90));
      // Los totales van sin caja: solo texto.
      expect(
        find.descendant(
          of: find.byType(MovementTotals),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material && widget.type != MaterialType.transparency,
          ),
        ),
        findsNothing,
      );
    });

    testWidgets('the totals take the same room whatever they have to say', (
      tester,
    ) async {
      Future<double> height(Widget totals) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: pistoTheme(Brightness.light),
            // En una lista, como en la pantalla: cada cosa mide lo suyo.
            home: Scaffold(body: ListView(children: [totals])),
          ),
        );
        return tester.getSize(find.byWidget(totals)).height;
      }

      Map<String, dynamic> row(String spent, String earned) => {
        'currency': 'HNL',
        'expense_minor': spent,
        'income_minor': earned,
      };
      final month = await height(
        MovementTotals(
          count: 48,
          title: 'Diciembre',
          summary: [row('8710005', '3013366')],
          currency: 'HNL',
          onTap: () {},
        ),
      );
      final filtered = await height(
        MovementTotals(
          count: 1034,
          summary: [row('126711886', '0')],
          currency: 'HNL',
          onClear: () {},
        ),
      );
      final searched = await height(
        MovementTotals(count: 1, summary: [row('0', '0')], currency: 'HNL'),
      );
      final waiting = await height(MovementTotals.skeleton());
      expect([filtered, searched, waiting], everyElement(month));
    });

    testWidgets('a screen reader hears the totals apart from the search', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await openSearch(tester);
      final totals = tester.getSemantics(find.byType(MovementTotals));
      expect(
        totals.label,
        startsWith(capitalized(formatMonthYear(DateTime.now()))),
      );
      expect(totals.label, contains('Salió'));
      expect(totals.label, isNot(contains('Buscar')));
      expect(
        totals.rect.height,
        lessThan(tester.getSize(find.byType(MovementTotals)).height + 1),
      );
      expect(
        tester.getSemantics(find.byType(EditableText)).label,
        isNot(contains('Salió')),
      );
      handle.dispose();
    });

    testWidgets('the search opens ready to write, and closing it lets it go', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(movementSearchKey));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(find.byType(TextField), 'luz');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(repository.pages.last['q'], 'luz');
      await tester.tap(find.byTooltip('Cerrar búsqueda'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(repository.pages.last.containsKey('q'), isFalse);
      // Al volver a abrirla empieza vacía.
      await openSearch(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    });

    testWidgets('the type is one more filter, with its name and its ×', (
      tester,
    ) async {
      await open(tester);
      expect(filterLabel(tester, 'tipo'), 'Tipo');
      await chooseKind(tester, 'transfer');
      await tester.pumpAndSettle();
      expect(filterLabel(tester, 'tipo'), 'Transferencias');
      expect(repository.filters.last['kind'], 'transfer');
      await tester.tap(find.byKey(movementFilterClearKey('tipo')));
      await tester.pumpAndSettle();
      expect(filterLabel(tester, 'tipo'), 'Tipo');
      expect(repository.pages.last.containsKey('kind'), isFalse);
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

    group('the filters', () {
      Finder clear(String name) => find.byKey(movementFilterClearKey(name));

      Future<void> tapFilter(WidgetTester tester, String name) async {
        await tester.ensureVisible(find.byKey(movementFilterKey(name)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(movementFilterKey(name)));
        await tester.pumpAndSettle();
      }

      testWidgets('are in view without opening anything, none on', (
        tester,
      ) async {
        await open(tester);
        expect(filterLabel(tester, 'fecha'), 'Fecha');
        expect(filterLabel(tester, 'cuenta'), 'Cuenta');
        expect(filterLabel(tester, 'categoría'), 'Categoría');
        expect(filterLabel(tester, 'anulados'), 'Anulados');
        for (final name in ['fecha', 'cuenta', 'categoría', 'anulados']) {
          expect(clear(name), findsNothing);
        }
        expect(find.byType(AccountWalletCard), findsNothing);
      });

      testWidgets('a date range is one tap: it applies and says its name', (
        tester,
      ) async {
        await open(tester);
        await tapFilter(tester, 'fecha');
        for (final range in [
          'Todas las fechas',
          'Hoy',
          'Esta semana',
          'Este mes',
          'Mes anterior',
          '30 días',
          'Otro rango…',
        ]) {
          expect(find.text(range), findsOneWidget, reason: range);
        }
        await tester.tap(find.text('30 días'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        final now = DateTime.now();
        final query = repository.filters.last;
        expect(
          query['from'],
          DateTime(now.year, now.month, now.day - 29).toUtc().toIso8601String(),
        );
        // Hasta hoy, incluido.
        expect(
          query['to'],
          DateTime(now.year, now.month, now.day + 1).toUtc().toIso8601String(),
        );
        // Un rango es un filtro, no dos. El día 30 es el mismo rango que «Este
        // mes», y se llama así.
        expect(
          filterLabel(tester, 'fecha'),
          now.day == 30 ? 'Este mes' : '30 días',
        );
        await tester.tap(clear('fecha'));
        await tester.pumpAndSettle();
        expect(repository.pages.last.containsKey('from'), isFalse);
        expect(repository.pages.last.containsKey('to'), isFalse);
        expect(filterLabel(tester, 'fecha'), 'Fecha');
      });

      testWidgets('an account is chosen from its sheet and let go with ×', (
        tester,
      ) async {
        await open(tester);
        await tapFilter(tester, 'cuenta');
        await tester.tap(find.byKey(accountPickerOptionKey('ws')));
        await tester.pumpAndSettle();
        expect(repository.filters.last['accountId'], 'ws');
        expect(filterLabel(tester, 'cuenta'), 'Cuenta ws');
        await tester.tap(clear('cuenta'));
        await tester.pumpAndSettle();
        expect(repository.pages.last.containsKey('accountId'), isFalse);
      });

      testWidgets('arriving with an account, its filter is the first in view', (
        tester,
      ) async {
        await open(tester, preset: const MovementsPreset(accountId: 'ws'));
        final account = tester.getRect(find.byKey(movementFilterKey('cuenta')));
        // Justo tras la lupa.
        expect(account.left, closeTo(20 + 44 + 8, 1));
        expect(account.right, lessThan(390));
        expect(filterLabel(tester, 'cuenta'), 'Cuenta ws');
        expect(
          tester.getRect(find.byKey(movementFilterKey('fecha'))).left,
          greaterThan(account.right),
        );
      });

      testWidgets('a category is chosen with the same picker as when adding', (
        tester,
      ) async {
        await open(tester, finance: QuickFinance());
        await tapFilter(tester, 'categoría');
        expect(find.byType(MovementCategoryPicker), findsOneWidget);
        expect(find.text('Buscar categoría'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('movement-category-food')).first,
        );
        await tester.pumpAndSettle();
        expect(repository.filters.last['categoryId'], 'food');
        expect(filterLabel(tester, 'categoría'), 'Comida');
      });

      testWidgets('only offers categories of the chosen type', (tester) async {
        await open(tester, finance: QuickFinance());
        await chooseKind(tester, 'income');
        await tester.pumpAndSettle();
        await tapFilter(tester, 'categoría');
        await tester.enterText(
          find.widgetWithText(TextField, 'Buscar categoría'),
          'o',
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('movement-category-salary')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('movement-category-food')),
          findsNothing,
        );
      });

      testWidgets('the same name in both types says which one is income', (
        tester,
      ) async {
        await open(
          tester,
          finance: QuickFinance([
            cat('a', 'Otros'),
            cat('b', 'Otros', kind: 'income'),
          ]),
        );
        await tapFilter(tester, 'categoría');
        await tester.enterText(
          find.widgetWithText(TextField, 'Buscar categoría'),
          'otros',
        );
        await tester.pump();
        expect(find.text('Otros (ingreso)'), findsOneWidget);
      });

      testWidgets('changing type drops a category that cannot match', (
        tester,
      ) async {
        await open(
          tester,
          finance: QuickFinance(),
          preset: const MovementsPreset(kind: 'expense', categoryId: 'food'),
        );
        // Volver a «Todos» la conserva; pasar a ingresos la suelta.
        await chooseKind(tester, null);
        await tester.pumpAndSettle();
        expect(repository.pages.last['categoryId'], 'food');
        await chooseKind(tester, 'income');
        await tester.pumpAndSettle();
        expect(repository.pages.last['kind'], 'income');
        expect(repository.pages.last.containsKey('categoryId'), isFalse);
        // Una transferencia no tiene categoría: no se ofrece ese filtro.
        await chooseKind(tester, 'transfer');
        await tester.pumpAndSettle();
        expect(find.byKey(movementFilterKey('categoría')), findsNothing);
      });

      testWidgets('cancelled movements are one tap, on and off', (
        tester,
      ) async {
        await open(tester);
        await tapFilter(tester, 'anulados');
        expect(repository.pages.last['includeCancelled'], 'true');
        expect(filterLabel(tester, 'anulados'), 'Con anulados');
        await tapFilter(tester, 'anulados');
        expect(repository.pages.last['includeCancelled'], 'false');
      });
    });

    group('the totals', () {
      testWidgets('with everything in view they are the month so far', (
        tester,
      ) async {
        await open(tester);
        final now = DateTime.now();
        final month = repository.filters.firstWhere((q) => q['limit'] == '1');
        expect(
          month['from'],
          DateTime(now.year, now.month).toUtc().toIso8601String(),
        );
        final totals = find.byType(MovementTotals);
        Finder inside(String text) =>
            find.descendant(of: totals, matching: find.text(text));
        expect(inside(capitalized(formatMonthYear(now))), findsOneWidget);
        expect(inside('26 movimientos'), findsOneWidget);
        expect(inside('Salió L 12.50'), findsOneWidget);
        // Tocarla deja la lista en ese mes.
        await tester.tap(totals);
        await tester.pumpAndSettle();
        expect(repository.pages.last['from'], month['from']);
        expect(repository.pages.last['to'], month['to']);
        expect(find.byKey(movementFilterClearKey('fecha')), findsOneWidget);
      });

      testWidgets('with filters they add up what matches, and clear them', (
        tester,
      ) async {
        await open(
          tester,
          preset: const MovementsPreset(kind: 'expense', categoryId: 'food'),
        );
        final semantics = tester.ensureSemantics();
        await tester.pump();
        expect(find.text('26 movimientos'), findsOneWidget);
        expect(find.text('Salió L 12.50'), findsOneWidget);
        // Quitarlos es un botón aparte, sin los importes dentro.
        expect(
          tester.getSemantics(find.text('Quitar filtros')).label,
          '26 movimientos\nQuitar filtros',
        );
        semantics.dispose();
        await tester.tap(find.text('Quitar filtros'));
        await tester.pumpAndSettle();
        expect(repository.pages.last.containsKey('categoryId'), isFalse);
        expect(repository.pages.last.containsKey('kind'), isFalse);
        expect(find.text('Quitar filtros'), findsNothing);
      });

      testWidgets('stay hidden along with the balances', (tester) async {
        final privacy = PrivacyController()..setHideTotals(true);
        addTearDown(privacy.dispose);
        await open(tester, privacy: privacy);
        final totals = find.byType(MovementTotals);
        expect(
          find.descendant(of: totals, matching: find.textContaining('12.50')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: totals,
            matching: find.text('Salió $maskedAmount'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('keep each currency apart, the space\'s own first', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MovementTotals(
                count: 1,
                currency: 'HNL',
                summary: const [
                  {
                    'currency': 'EUR',
                    'income_minor': '0',
                    'expense_minor': '500',
                  },
                  {
                    'currency': 'HNL',
                    'income_minor': '700',
                    'expense_minor': '100',
                  },
                ],
              ),
            ),
          ),
        );
        expect(find.text('1 movimiento'), findsOneWidget);
        expect(find.text('Salió L 1.00 · €5.00'), findsOneWidget);
        expect(find.text('Entró L 7.00'), findsOneWidget);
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

      Finder inSheet(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );

      testWidgets('the note is not repeated when it is already the title', (
        tester,
      ) async {
        await openDetail(tester);
        expect(find.text('Almuerzo'), findsNWidgets(2)); // fila y título
        expect(find.text('Nota'), findsNothing);
        expect(inSheet('Fecha'), findsOneWidget);
      });

      testWidgets('one main action; cancelling is a quiet red text button', (
        tester,
      ) async {
        await openDetail(tester);
        expect(find.widgetWithText(FilledButton, 'Corregir'), findsOneWidget);
        // Un solo botón con relleno: los demás son botones de texto.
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
        expect(inSheet('Fecha'), findsOneWidget);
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
