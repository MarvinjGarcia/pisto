import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

import 'amount_helpers.dart';

import 'movements_test.dart' show FakeMovements, record, space;

import 'package:money_manager/core/motion/staggered_entry.dart';
import 'package:money_manager/features/movements/movement_flow.dart';

import 'quick_add_test.dart'
    show QuickFinance, RejectingMovements, ScriptedMovements;

/// El historial no se puede consultar: no se sabe si el espacio está vacío.
class NoHistoryMovements extends FakeMovements {
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async => throw Exception('private');
}

void main() {
  final vibrations = <String>[];
  var firstMovements = 0;

  setUp(() {
    vibrations.clear();
    firstMovements = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            vibrations.add(call.arguments as String);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> open(
    WidgetTester tester,
    FakeMovements repository, {
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showQuickAdd(
                context,
                workspace: space,
                finance: QuickFinance(),
                repository: repository,
                usage: MemoryUsageStore(),
                onFirstMovement: () => firstMovements++,
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, {String keys = '5'}) async {
    await fillMovement(tester, amount: keys);
  }

  testWidgets('the sheet arrives in parts: amount, form, keypad, buttons', (
    tester,
  ) async {
    await open(tester, FakeMovements(), settle: false);
    await tester.pump();
    await tester.pump();
    final parts = find.descendant(
      of: find.byType(MovementFlow),
      matching: find.byType(StaggeredEntry),
    );
    List<StaggeredEntry> entries() =>
        tester.widgetList<StaggeredEntry>(parts).toList();
    // De arriba abajo, cada una un turno después que la anterior.
    expect([for (final part in entries()) part.index], [2, 3, 4, 5]);
    double shown(int at) => tester
        .widget<Opacity>(
          find
              .descendant(of: parts.at(at), matching: find.byType(Opacity))
              .first,
        )
        .opacity;
    await tester.pump(const Duration(milliseconds: 260));
    expect(shown(0), greaterThan(shown(3)));
    expect(shown(3), lessThan(1));
    // Ya se puede teclear aunque aún estén llegando.
    await tester.pumpAndSettle();
    expect([for (var i = 0; i < 4; i++) shown(i)], everyElement(1));
    // Después nada vuelve a entrar: lo que se monte luego aparece en su sitio.
    await fill(tester);
    await tester.pumpAndSettle();
    expect(entries().every((part) => !part.enabled), isTrue);
  });

  testWidgets('with reduced motion the sheet is whole from the start', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester, FakeMovements(), settle: false);
    await tester.pump();
    await tester.pump();
    expect(
      find.descendant(
        of: find.descendant(
          of: find.byType(MovementFlow),
          matching: find.byType(StaggeredEntry),
        ),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('saving gives one medium tap, and again for "añadir otro"', (
    tester,
  ) async {
    await open(tester, FakeMovements());
    await fill(tester, keys: '12');
    // Cada tecla del teclado de la hoja vibra apenas; nada más.
    expect(vibrations, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.selectionClick',
    ], reason: 'teclear vibra apenas');
    vibrations.clear();
    await tester.tap(find.text('Y otro'));
    await tester.pumpAndSettle();
    expect(vibrations, ['HapticFeedbackType.mediumImpact']);
    await fill(tester, keys: '7');
    vibrations.clear();
    await tester.tap(find.text('Guardar gasto'));
    await tester.pumpAndSettle();
    expect(vibrations, ['HapticFeedbackType.mediumImpact']);
  });

  testWidgets('a rejected save does not vibrate; the retry does', (
    tester,
  ) async {
    await open(tester, RejectingMovements());
    await fill(tester);
    vibrations.clear();
    await tester.tap(find.text('Guardar gasto'));
    await tester.pumpAndSettle();
    expect(vibrations, isEmpty);
    await tester.tap(find.text('Guardar gasto'));
    await tester.pumpAndSettle();
    expect(vibrations, ['HapticFeedbackType.mediumImpact']);
  });

  group('first movement', () {
    testWidgets('is reported once even if several are saved in a row', (
      tester,
    ) async {
      await open(tester, ScriptedMovements([]));
      await fill(tester);
      await tester.tap(find.text('Y otro'));
      await tester.pumpAndSettle();
      expect(firstMovements, 1);
      await fill(tester, keys: '7');
      await tester.tap(find.text('Y otro'));
      await tester.pumpAndSettle();
      expect(firstMovements, 1);
    });

    testWidgets('waits for the save to be confirmed', (tester) async {
      await open(tester, ScriptedMovements([]));
      await fill(tester);
      expect(firstMovements, 0);
    });

    testWidgets('is not reported when the space already has movements', (
      tester,
    ) async {
      await open(tester, ScriptedMovements([record()]));
      await fill(tester);
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(firstMovements, 0);
    });

    testWidgets('an opening balance alone still counts as no history', (
      tester,
    ) async {
      await open(tester, ScriptedMovements([record(kind: 'opening_balance')]));
      await fill(tester);
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(firstMovements, 1);
    });

    testWidgets('is not guessed when the history cannot be read', (
      tester,
    ) async {
      await open(tester, NoHistoryMovements());
      await fill(tester);
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(firstMovements, 0, reason: 'no se asume que esté vacío');
    });

    testWidgets('after an uncertain answer it is reported on the retry', (
      tester,
    ) async {
      final repository = ScriptedMovements([]);
      await open(tester, repository);
      repository.fail = true;
      await fill(tester);
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(firstMovements, 0);
      expect(find.text('Reintentar'), findsWidgets);
      await tester.tap(find.widgetWithText(FilledButton, 'Reintentar'));
      await tester.pumpAndSettle();
      expect(firstMovements, 1);
    });
  });
}
