import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movement_filter_helpers.dart';
import 'movements_test.dart' show FakeMovements, record, space;
import 'quick_add_test.dart' show QuickFinance;

/// Una lista que no encuentra nada cuando hay texto buscado.
class EmptyOnSearch extends FakeMovements {
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    if (query['q'] == null) return super.movements(workspace, query);
    filters.add(Map.of(query));
    return MovementPage({'items': [], 'total': 0, 'summary': []});
  }
}

/// El servidor rechaza anular.
class CancelFails extends FakeMovements {
  int attempts = 0;

  /// Tres movimientos con identificadores distintos, como en la realidad.
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    final offset = int.parse(query['offset'] ?? '0');
    return MovementPage({
      'items': [record()..['id'] = 'movement-$offset'],
      'total': 3,
      'summary': [],
    });
  }

  @override
  Future<void> cancelMovement(String workspace, String id) async {
    attempts++;
    throw const ApiException('No se pudo anular', status: 400);
  }
}

/// Restaurar falla con el estado HTTP indicado.
class RestoreFails extends FakeMovements {
  RestoreFails(this.status);
  final int status;
  @override
  Future<void> restoreMovement(String workspace, String id) async =>
      throw ApiException('private', status: status);
}

/// Con un movimiento restaurado en su historial.
class WithHistory extends FakeMovements {
  @override
  Future<List<Map<String, dynamic>>> revisions(
    String workspace,
    String id,
  ) async => [
    for (final action in ['cancel', 'restore', 'edit'])
      {
        'action': action,
        'created_at': '2026-10-10T12:00:00Z',
        'snapshot': {
          'occurred_at': '2026-10-09T12:00:00Z',
          'note': '',
          'entries': [
            {'amount_minor': '-1250', 'currency': 'HNL'},
          ],
        },
      },
  ];
}

class Signal extends ChangeNotifier {
  bool get listening => hasListeners;
  void fire() => notifyListeners();
}

void main() {
  var changes = 0;

  Future<void> open(
    WidgetTester tester,
    FakeMovements repository, {
    Workspace workspace = space,
    Listenable? refresh,
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MovementsScreen(
            key: UniqueKey(),
            workspace: workspace,
            finance: QuickFinance(),
            repository: repository,
            refresh: refresh,
            onDataChanged: () => changes++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Primeras páginas pedidas con búsqueda.
  List<Map<String, String>> searches(FakeMovements repository) => repository
      .filters
      .where((f) => f['offset'] == '0' && f.containsKey('q'))
      .toList();

  group('search', () {
    testWidgets('waits a moment, then searches the trimmed text', (
      tester,
    ) async {
      final repository = FakeMovements();
      await open(tester, repository);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), '  peña ');
      await tester.pump(const Duration(milliseconds: 300));
      expect(searches(repository), isEmpty, reason: 'sigue escribiendo');
      await tester.pump(const Duration(milliseconds: 100));
      expect(searches(repository).single['q'], 'peña');
      await tester.pumpAndSettle();
    });

    testWidgets('typing fast asks only once', (tester) async {
      final repository = FakeMovements();
      await open(tester, repository);
      for (final text in ['p', 'pe', 'peñ', 'peña']) {
        await openSearch(tester);
        await tester.enterText(find.byType(TextField), text);
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(searches(repository), hasLength(1));
      expect(searches(repository).single['q'], 'peña');
      await tester.pumpAndSettle();
    });

    testWidgets('the keyboard search key does not wait', (tester) async {
      final repository = FakeMovements();
      await open(tester, repository);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'luz');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(searches(repository).single['q'], 'luz');
      await tester.pumpAndSettle();
    });

    testWidgets('clearing it brings the whole list back', (tester) async {
      final repository = FakeMovements();
      await open(tester, repository);
      expect(find.byTooltip('Borrar búsqueda'), findsNothing);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'luz');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Borrar búsqueda'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      final last = repository.filters.lastWhere((f) => f['offset'] == '0');
      expect(last.containsKey('q'), isFalse);
      expect(find.byTooltip('Borrar búsqueda'), findsNothing);
    });

    testWidgets('no results explains it and offers to clear the search', (
      tester,
    ) async {
      final repository = EmptyOnSearch();
      await open(tester, repository);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        find.text('No encontramos movimientos con «zzz».'),
        findsOneWidget,
      );
      await tester.tap(find.text('Borrar búsqueda'));
      await tester.pumpAndSettle();
      expect(find.text('Almuerzo'), findsWidgets);
      expect(find.textContaining('No encontramos'), findsNothing);
    });

    testWidgets(
      'a search keeps the other filters, and "Quitar filtros" also clears it',
      (tester) async {
        final repository = EmptyOnSearch();
        await open(tester, repository);
        await chooseKind(tester, 'expense');
        await tester.pumpAndSettle();
        await openSearch(tester);
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        final request = searches(repository).last;
        expect(request['q'], 'zzz');
        expect(request['kind'], 'expense');
        expect(
          find.text('No hay movimientos para estos filtros.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Quitar filtros'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(repository.filters.last.containsKey('q'), isFalse);
        expect(find.text('Almuerzo'), findsWidgets);
      },
    );

    testWidgets('a pending search does not outlive the screen', (tester) async {
      final repository = FakeMovements();
      await open(tester, repository);
      await openSearch(tester);
      await tester.enterText(find.byType(TextField), 'luz');
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(seconds: 1));
      expect(searches(repository), isEmpty);
    });
  });

  group('swipe to cancel and undo', () {
    Future<void> swipe(WidgetTester tester) async {
      await tester.drag(find.text('Almuerzo').first, const Offset(-600, 0));
      await tester.pumpAndSettle();
    }

    testWidgets('a swipe cancels without asking and offers "Deshacer"', (
      tester,
    ) async {
      final repository = FakeMovements();
      await open(tester, repository);
      await swipe(tester);
      expect(
        find.text('Anular movimiento'),
        findsNothing,
        reason: 'sin diálogo',
      );
      expect(repository.cancellations, 1);
      expect(find.text('Movimiento anulado'), findsOneWidget);
      expect(find.text('Deshacer'), findsOneWidget);
      expect(
        changes,
        greaterThan(0),
        reason: 'saldos y estadísticas cambiaron',
      );
    });

    testWidgets('"Deshacer" restores it and says so', (tester) async {
      final repository = FakeMovements();
      await open(tester, repository);
      await swipe(tester);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repository.restores, 1);
      expect(find.text('Movimiento restaurado'), findsOneWidget);
      expect(find.textContaining(' · Anulado'), findsNothing);
    });

    testWidgets('only editors swipe, and only live movements', (tester) async {
      await open(
        tester,
        FakeMovements(),
        workspace: const Workspace(
          id: 'ws',
          name: 'Personal',
          currency: 'HNL',
          role: 'viewer',
        ),
      );
      expect(find.byType(Dismissible), findsNothing);
      final cancelled = FakeMovements()..cancellations = 1;
      await open(tester, cancelled);
      expect(find.byType(Dismissible), findsNothing, reason: 'ya está anulado');
    });

    testWidgets('the row comes back, with the reason, if the server refuses', (
      tester,
    ) async {
      final repository = CancelFails();
      await open(tester, repository);
      await swipe(tester);
      expect(repository.attempts, 1);
      expect(
        find.text('Almuerzo'),
        findsWidgets,
        reason: 'se volvió a leer la lista',
      );
      expect(find.text('No se pudo anular'), findsOneWidget);
      expect(find.text('Movimiento anulado'), findsNothing);
      expect(find.text('Deshacer'), findsNothing);
    });
  });

  group('restore from the detail', () {
    testWidgets('a cancelled movement offers "Restaurar", not "Anular"', (
      tester,
    ) async {
      final repository = FakeMovements()..cancellations = 1;
      await open(tester, repository);
      await tester.tap(find.text('Almuerzo').first);
      await tester.pumpAndSettle();
      expect(find.text('Restaurar'), findsOneWidget);
      expect(find.text('Anular'), findsNothing);
      expect(find.text('Corregir'), findsNothing);
      await tester.tap(find.text('Restaurar'));
      await tester.pumpAndSettle();
      expect(repository.restores, 1);
      expect(find.text('Movimiento restaurado'), findsOneWidget);
      expect(changes, greaterThan(0));
    });

    testWidgets('an archived account is explained, anything else is generic', (
      tester,
    ) async {
      await open(tester, RestoreFails(400)..cancellations = 1);
      await tester.tap(find.text('Almuerzo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restaurar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('cuenta del movimiento está archivada'),
        findsOneWidget,
      );
      expect(find.text('private'), findsNothing);
      await open(tester, RestoreFails(503)..cancellations = 1);
      await tester.tap(find.text('Almuerzo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restaurar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos deshacer'), findsOneWidget);
      expect(find.text('private'), findsNothing);
    });

    testWidgets('the history names the three kinds of change', (tester) async {
      await open(tester, WithHistory());
      await tester.tap(find.text('Almuerzo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambios'));
      await tester.pumpAndSettle();
      expect(find.text('Anulación'), findsOneWidget);
      expect(find.text('Restauración'), findsOneWidget);
      expect(find.text('Corrección'), findsOneWidget);
    });
  });

  group('correcting', () {
    testWidgets('"Corregir" opens the quick sheet filled in and refreshes', (
      tester,
    ) async {
      final repository = FakeMovements();
      await open(tester, repository);
      await tester.tap(find.text('Almuerzo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Corregir'));
      await tester.pumpAndSettle();
      expect(find.text('Corregir movimiento'), findsOneWidget);
      expect(find.text('12.50'), findsOneWidget);
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(repository.edited, record()['id']);
      expect(changes, greaterThan(0));
      expect(find.text('Corregir movimiento'), findsNothing);
    });

    testWidgets('closing the sheet without saving still re-reads the list', (
      tester,
    ) async {
      final repository = FakeMovements();
      await open(tester, repository);
      final before = repository.filters.length;
      await tester.tap(find.text('Almuerzo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Corregir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(repository.saves, isEmpty);
      expect(repository.filters.length, greaterThan(before));
    });
  });

  testWidgets('it stops listening for refreshes when it goes away', (
    tester,
  ) async {
    final signal = Signal();
    addTearDown(signal.dispose);
    await open(tester, FakeMovements(), refresh: signal);
    expect(signal.listening, isTrue);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(signal.listening, isFalse);
  });
}
