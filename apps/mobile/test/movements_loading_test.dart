import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/movements/movement_filters.dart';
import 'package:money_manager/features/movements/movement_groups.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movement_row.dart';
import 'package:money_manager/features/movements/movement_totals.dart';
import 'package:money_manager/features/movements/movements_screen.dart';

import 'movement_filter_helpers.dart';
import 'movements_test.dart' show FakeMovements, record, space;
import 'quick_add_test.dart' show QuickFinance;

/// Un servidor con [count] movimientos de verdad: filtra por tipo, pagina y
/// quita los anulados. Con [gate] las respuestas de la lista esperan; con
/// [failing] fallan las que cumplan la condición.
class Server extends FakeMovements {
  Server(int count, {this.perDay = 4})
    : rows = [
        for (var i = 0; i < count; i++)
          record(kind: i.isEven ? 'expense' : 'income')
            ..['id'] = 'm$i'
            ..['note'] = 'Movimiento $i'
            ..['occurred_at'] = DateTime.utc(
              2026,
              10,
              20,
              18,
            ).subtract(Duration(days: i ~/ perDay)).toIso8601String(),
      ];
  final int perDay;
  List<Map<String, dynamic>> rows;
  Completer<void>? gate, writeGate;
  bool Function(Map<String, String> query)? failing;
  final cancelled = <String>[];
  final refused = <String>{};

  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    final failed = failing?.call(query) ?? false;
    // La respuesta es la foto de cuando se pidió, aunque llegue más tarde.
    final matching = rows
        .where((r) => query['kind'] == null || r['kind'] == query['kind'])
        .toList();
    if (query['limit'] != '1') await gate?.future;
    if (failed) throw const ApiException('Sin conexión', status: 503);
    final offset = int.parse(query['offset'] ?? '0');
    return MovementPage({
      'items': matching
          .skip(offset)
          .take(int.parse(query['limit'] ?? '25'))
          .toList(),
      'total': matching.length,
      'summary': [
        {'currency': 'HNL', 'income_minor': '0', 'expense_minor': '1250'},
      ],
    });
  }

  @override
  Future<void> cancelMovement(String workspace, String id) async {
    await writeGate?.future;
    if (refused.contains(id)) {
      throw const ApiException('No se pudo anular', status: 409);
    }
    cancelled.add(id);
    rows = rows.where((r) => r['id'] != id).toList();
  }
}

void main() {
  late QuickFinance finance;
  late ValueNotifier<int> refresh;
  setUp(() {
    finance = QuickFinance();
    refresh = ValueNotifier(0);
  });
  tearDown(() => refresh.dispose());

  // Con la letra de verdad: lo que mide cada cosa importa.
  setUpAll(() async {
    final fonts = FontLoader('Gabarito')
      ..addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
    await fonts.load();
  });

  Future<void> open(
    WidgetTester tester,
    MovementRepository repository, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(
          body: MovementsScreen(
            workspace: space,
            finance: finance,
            repository: repository,
            refresh: refresh,
            showCreateButton: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  /// Baja hasta el final de lo cargado, y deja que se cargue lo que falte.
  Future<void> toEnd(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      final before = position(tester).pixels;
      position(tester).jumpTo(position(tester).maxScrollExtent);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      if (position(tester).pixels == before &&
          position(tester).maxScrollExtent == before) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('the next page', () {
    testWidgets('failing is asked once, says so at the end, and waits', (
      tester,
    ) async {
      final server = Server(60)
        ..failing = (query) => int.parse(query['offset'] ?? '0') > 0;
      await open(tester, server);
      await toEnd(tester);
      final asked = server.pages.length;
      expect(server.pages.last['offset'], '25');
      expect(find.text('No pudimos cargar más movimientos.'), findsOneWidget);
      // Antes se volvía a pedir en cada cuadro, sin parar.
      await tester.pump(const Duration(seconds: 2));
      position(tester).jumpTo(position(tester).maxScrollExtent - 40);
      await tester.pump(const Duration(seconds: 2));
      expect(server.pages.length, asked);
      // A la vista, encima de la barra.
      expect(
        tester.getRect(find.text('Reintentar')).bottom,
        lessThanOrEqualTo(844),
      );
      server.failing = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('No pudimos cargar más movimientos.'), findsNothing);
      expect(server.pages[asked]['offset'], '25');
    });

    testWidgets('stopping near the end brings one more, not all of them', (
      tester,
    ) async {
      final server = Server(200);
      await open(tester, server);
      expect(server.pages.length, 1);
      position(tester).jumpTo(position(tester).maxScrollExtent - 400);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect([for (final page in server.pages) page['offset']], ['0', '25']);
    });

    testWidgets('repeating rows already in view does not double them', (
      tester,
    ) async {
      final server = Server(40);
      await open(tester, server, size: const Size(390, 3000));
      // Con otro nuevo arriba, la página siguiente repite el último.
      await toEnd(tester);
      expect(find.text('40 movimientos en total'), findsOneWidget);
      final seen = tester
          .widgetList<MovementRow>(
            find.byType(MovementRow, skipOffstage: false),
          )
          .map((row) => row.movement.id)
          .toList();
      expect(seen.toSet().length, seen.length);
    });
  });

  group('changing filters', () {
    testWidgets('is one single request', (tester) async {
      final server = Server(60);
      await open(tester, server);
      final before = server.filters.length, catalog = finance.calls.length;
      await chooseKind(tester, 'expense');
      await tester.pump();
      expect(server.filters.length, before + 1);
      expect(finance.calls.length, catalog);
      await tester.pumpAndSettle();
      expect(server.filters.last['kind'], 'expense');
    });

    testWidgets('nothing moves while it loads, and old rows are out of reach', (
      tester,
    ) async {
      final server = Server(20);
      await open(tester, server);
      final row = find.byType(MovementRow).first;
      final top = tester.getTopLeft(row).dy;
      server.gate = Completer();
      await chooseKind(tester, 'income');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(tester.getTopLeft(row).dy, closeTo(top, .5));
      // El recibo de una fila que ya no toca no se abre.
      await tester.tap(row, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing);
      // Ni se enseña un recuento que no es el de lo elegido.
      expect(find.text('20 movimientos'), findsNothing);
      server.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(tester.getTopLeft(row).dy, closeTo(top, .5));
      expect(find.text('10 movimientos'), findsOneWidget);
      expect(find.text('Movimiento 0'), findsNothing);
      expect(find.text('Movimiento 1'), findsOneWidget);
    });

    testWidgets('failing does not leave the previous rows under the new one', (
      tester,
    ) async {
      final server = Server(20);
      await open(tester, server);
      expect(find.text('Movimiento 0'), findsOneWidget);
      server.failing = (query) => query['kind'] == 'income';
      await chooseKind(tester, 'income');
      await tester.pumpAndSettle();
      expect(find.byType(MovementRow), findsNothing);
      expect(find.byType(MovementTotals), findsNothing);
      expect(find.text('No hay movimientos para estos filtros.'), findsNothing);
      server.failing = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Movimiento 1'), findsOneWidget);
      expect(find.text('Movimiento 0'), findsNothing);
    });

    testWidgets('a slow answer to a filter already changed is ignored', (
      tester,
    ) async {
      final server = Server(20);
      await open(tester, server);
      final slow = server.gate = Completer();
      await chooseKind(tester, 'income');
      await tester.pump();
      server.gate = null;
      await chooseKind(tester, 'expense');
      await tester.pumpAndSettle();
      slow.complete();
      await tester.pumpAndSettle();
      expect(find.text('Movimiento 0'), findsOneWidget);
      expect(find.text('Movimiento 1'), findsNothing);
    });
  });

  group('refreshing', () {
    testWidgets('a long list keeps its place and asks for all of it', (
      tester,
    ) async {
      final server = Server(260);
      await open(tester, server);
      for (var i = 0; i < 12; i++) {
        await toEnd(tester);
        if (find.textContaining('en total').evaluate().isNotEmpty) break;
      }
      expect(find.text('260 movimientos en total'), findsOneWidget);
      final place = position(tester).pixels;
      final asked = server.pages.length;
      refresh.value++;
      await tester.pumpAndSettle();
      expect(
        [
          for (final page in server.pages.skip(asked))
            (page['offset'], page['limit']),
        ],
        [('0', '100'), ('100', '100'), ('200', '60')],
      );
      expect(position(tester).pixels, closeTo(place, 1));
      expect(find.text('260 movimientos en total'), findsOneWidget);
    });

    testWidgets(
      'in the background shows nothing, and failing changes nothing',
      (tester) async {
        final server = Server(20);
        await open(tester, server);
        server
          ..gate = Completer()
          ..failing = (_) => true;
        refresh.value++;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(LinearProgressIndicator), findsNothing);
        server.gate!.complete();
        await tester.pumpAndSettle();
        expect(find.text('Movimiento 0'), findsOneWidget);
        expect(find.text('Reintentar'), findsNothing);
      },
    );

    testWidgets('does not block "Corregir"', (tester) async {
      final server = Server(20);
      await open(tester, server);
      await tester.tap(find.text('Movimiento 0'));
      await tester.pumpAndSettle();
      server.gate = Completer();
      refresh.value++;
      await tester.pump();
      await tester.tap(find.text('Corregir'));
      await tester.pumpAndSettle();
      expect(find.text('Corregir movimiento'), findsOneWidget);
      server.gate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('does not block "Anular", nor brings the row back', (
      tester,
    ) async {
      final server = Server(20);
      await open(tester, server);
      await tester.tap(find.text('Movimiento 0'));
      await tester.pumpAndSettle();
      final stale = server.gate = Completer();
      refresh.value++;
      await tester.pump();
      await tester.tap(find.text('Anular'));
      await tester.pumpAndSettle();
      server
        ..gate = null
        ..writeGate = Completer();
      await tester.tap(find.widgetWithText(FilledButton, 'Anular'));
      await tester.pumpAndSettle();
      expect(find.text('Movimiento 0'), findsNothing);
      // Llega la lista que se pidió antes de anular: todavía lo trae.
      stale.complete();
      await tester.pumpAndSettle();
      expect(find.text('Movimiento 0'), findsNothing);
      server.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(server.cancelled, ['m0']);
      expect(find.text('Movimiento 0'), findsNothing);
      expect(find.text('Movimiento 1'), findsOneWidget);
    });
  });

  testWidgets('two swipes in a row cancel both, and a refusal is told', (
    tester,
  ) async {
    final server = Server(20)
      ..writeGate = Completer()
      ..refused.add('m0');
    await open(tester, server);
    for (final note in ['Movimiento 0', 'Movimiento 1']) {
      await tester.drag(find.text(note), const Offset(-600, 0));
      await tester.pumpAndSettle();
    }
    server.writeGate!.complete();
    await tester.pumpAndSettle();
    expect(server.cancelled, ['m1']);
    expect(find.text('Movimiento 1'), findsNothing);
    expect(find.text('Movimiento 0'), findsOneWidget);
    expect(find.text('No se pudo anular'), findsOneWidget);
  });

  testWidgets('a day still to be completed does not show a partial net', (
    tester,
  ) async {
    // 30 en el mismo día: la primera página trae 25.
    final server = Server(30, perDay: 30)
      ..failing = (query) => int.parse(query['offset'] ?? '0') > 0;
    await open(tester, server);
    DayHeader header() => tester.widget<DayHeader>(
      find.byType(DayHeader, skipOffstage: false).first,
    );
    expect(header().complete, isFalse);
    server.failing = null;
    await toEnd(tester);
    await tester.pumpAndSettle();
    position(tester).jumpTo(0);
    await tester.pumpAndSettle();
    expect(header().complete, isTrue);
  });

  group('balance adjustments', () {
    Map<String, dynamic> adjustment(int i) => record()
      ..['id'] = 'a$i'
      ..['note'] = 'Ajuste de saldo'
      ..['category_id'] = null
      ..['category_name'] = null
      ..['occurred_at'] = '2026-10-20T1$i:00:00Z'
      ..['entries'] = [
        {
          'account_id': 'c$i',
          'account_name': 'Cuenta $i',
          'currency': 'HNL',
          'amount_minor': '-1000',
        },
      ];

    test('two or more of a day go together, where the first one was', () {
      Movement of(Map<String, dynamic> data) => Movement(data);
      final day = DateTime(2026, 10, 20);
      final meal = of(record()..['id'] = 'meal');
      final entries = dayEntries(
        DayGroup(day, [of(adjustment(3)), meal, of(adjustment(1))]),
      );
      expect(entries.length, 2);
      final group = entries.first as AdjustmentGroup;
      expect(group.caption, '2 cuentas');
      expect(group.net, {'HNL': BigInt.from(-2000)});
      expect(entries.last, same(meal));
      // Uno solo sigue siendo una fila como las demás.
      expect(dayEntries(DayGroup(day, [of(adjustment(1)), meal])).length, 2);
      expect(
        dayEntries(DayGroup(day, [of(adjustment(1))])).single,
        isA<Movement>(),
      );
    });

    test('a movement with a category or another note is not one', () {
      expect(isBalanceAdjustment(Movement(adjustment(1))), isTrue);
      expect(isBalanceAdjustment(Movement(record())), isFalse);
      expect(
        isBalanceAdjustment(Movement(record()..['note'] = 'Ajuste de saldo')),
        isFalse,
      );
    });

    testWidgets('open on a tap, and close again', (tester) async {
      final server = Server(4)
        ..rows.insertAll(0, [adjustment(3), adjustment(2), adjustment(1)]);
      await open(tester, server);
      expect(find.byType(AdjustmentsRow), findsOneWidget);
      expect(find.text('Cuenta 2'), findsNothing);
      // Su importe va a la derecha, junto a la flecha.
      final row = tester.getRect(find.byType(AdjustmentsRow));
      final net = tester.getRect(
        find.descendant(
          of: find.byType(AdjustmentsRow),
          matching: find.text('−L 30.00'),
        ),
      );
      expect(net.right, closeTo(row.right - 14 - 18 - 6, 1));
      await tester.tap(find.byType(AdjustmentsRow));
      await tester.pumpAndSettle();
      expect(find.text('Cuenta 2'), findsOneWidget);
      expect(find.byType(MovementRow), findsNWidgets(7));
      // Un ajuste no se repite: se vuelve a ajustar la cuenta.
      await tester.tap(find.text('Cuenta 2'));
      await tester.pumpAndSettle();
      expect(find.text('Corregir'), findsOneWidget);
      expect(find.text('Repetir'), findsNothing);
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AdjustmentsRow));
      await tester.pumpAndSettle();
      expect(find.text('Cuenta 2'), findsNothing);
    });
  });

  group('from the receipt', () {
    testWidgets('its category and its account filter the list', (tester) async {
      final server = Server(20);
      await open(tester, server);
      await tester.tap(find.text('Movimiento 0'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('receipt:Categoría')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(server.pages.last['categoryId'], 'food');
      expect(find.byKey(movementFilterClearKey('categoría')), findsOneWidget);
      // Lo que ya filtra no se ofrece otra vez; la cuenta se suma.
      await tester.tap(find.text('Movimiento 0'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('receipt:Categoría')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('receipt:Cuenta')));
      await tester.pumpAndSettle();
      expect(server.pages.last['categoryId'], 'food');
      expect(server.pages.last['accountId'], 'cash');
    });

    testWidgets('"Repetir" saves a new one, dated today', (tester) async {
      final server = Server(20);
      await open(tester, server);
      await tester.tap(find.text('Movimiento 0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repetir'));
      await tester.pumpAndSettle();
      expect(find.text('Repetir movimiento'), findsOneWidget);
      expect(server.saves, isEmpty, reason: 'hay que confirmarlo');
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      final saved = server.saves.single;
      expect(server.edited, isNull, reason: 'es uno nuevo');
      expect(saved['amountMinor'], '1250');
      expect(saved['categoryId'], 'food');
      expect(saved['accountId'], 'cash');
      expect(saved['note'], 'Movimiento 0');
      final when = DateTime.parse(saved['occurredAt'] as String);
      expect(DateTime.now().difference(when).inMinutes.abs(), lessThan(2));
      expect(find.textContaining('Gasto de L 12.50'), findsOneWidget);
    });
  });
}
