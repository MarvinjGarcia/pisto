import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/accounts/account_mini_card.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/note_suggestions.dart';
import 'package:money_manager/features/movements/amount_keypad.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';

import 'amount_helpers.dart';
import 'movement_flow_test.dart' show FlowFinance;
import 'movements_test.dart' show FakeMovements, space;

int _serial = 0;

Movement move(
  String note, {
  String kind = 'expense',
  String? category = 'streaming',
  DateTime? at,
  bool cancelled = false,
}) => Movement({
  'id': 'm${_serial++}',
  'kind': kind,
  'category_id': category,
  'occurred_at': (at ?? DateTime.utc(2026, 10, 1, 12)).toIso8601String(),
  'note': note,
  'deleted_at': cancelled ? '2026-10-10T00:00:00Z' : null,
  'entries': <Map<String, dynamic>>[],
});

List<String> suggest(
  List<Movement> history, {
  String kind = 'expense',
  String? category = 'streaming',
  int limit = maxNoteSuggestions,
}) => noteSuggestions(history, kind: kind, categoryId: category, limit: limit);

/// Historial de la prueba de pantalla: lo que el servidor devuelve como
/// «movimientos recientes» al abrir el registro.
class HistoryMovements extends FakeMovements {
  HistoryMovements(this.history);
  final List<Movement> history;
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async => MovementPage({
    'items': [for (final movement in history) movement.data],
    'total': history.length,
    'summary': <Map<String, dynamic>>[],
  });
}

void main() {
  group('noteSuggestions', () {
    test('puts the most repeated first, then the most recent', () {
      final history = [
        move('Disney+', at: DateTime.utc(2026, 9, 1)),
        move('Netflix', at: DateTime.utc(2026, 8, 1)),
        move('Netflix', at: DateTime.utc(2026, 9, 1)),
        move('Spotify', at: DateTime.utc(2026, 10, 1)),
        move('Spotify', at: DateTime.utc(2026, 7, 1)),
        move('Max', at: DateTime.utc(2026, 10, 5)),
      ];
      // Netflix y Spotify (2 veces; Spotify es más reciente), luego Max
      // (1 vez, la más reciente) y Disney+ (1 vez).
      expect(suggest(history), ['Spotify', 'Netflix', 'Max', 'Disney+']);
    });

    test('treats case, accents and spaces as the same note', () {
      final history = [
        move('netflix', at: DateTime.utc(2026, 8, 1)),
        move('  Netflix ', at: DateTime.utc(2026, 9, 1)),
        move('NETFLIX', at: DateTime.utc(2026, 7, 1)),
        move('Café   Juan', at: DateTime.utc(2026, 9, 2)),
        move('cafe juan', at: DateTime.utc(2026, 9, 3)),
      ];
      // Una sola entrada por nota (Netflix 3 veces, café 2), cada una con su
      // grafía más reciente.
      expect(suggest(history), ['Netflix', 'cafe juan']);
    });

    test('ignores empty, long, cancelled, other category and other type', () {
      final history = [
        move(''),
        move('   '),
        move('Una nota que es una frase demasiado larga'),
        move('Fantasma', cancelled: true),
        move('Uber', category: 'transport'),
        move('Sueldo', kind: 'income'),
        move('Netflix'),
      ];
      expect(suggest(history), ['Netflix']);
    });

    test('a note exactly at the length limit is still offered', () {
      final text = 'a' * maxSuggestedNoteLength;
      expect(suggest([move(text), move('${text}b')]), [text]);
    });

    test('offers at most six by default, or the limit given', () {
      final history = [for (var i = 0; i < 9; i++) move('Nota $i')];
      expect(suggest(history), hasLength(maxNoteSuggestions));
      expect(suggest(history, limit: 2), hasLength(2));
    });

    test('a category is needed, except for transfers', () {
      final history = [
        move('Netflix'),
        move('Pago de tarjeta', kind: 'transfer', category: null),
      ];
      expect(suggest(history, category: null), isEmpty);
      expect(suggest(history, kind: 'transfer', category: null), [
        'Pago de tarjeta',
      ]);
    });

    test('is empty without history', () {
      expect(suggest(const []), isEmpty);
    });
  });

  group('matchingNoteSuggestions', () {
    const all = ['Netflix', 'Spotify', 'Café Juan'];

    test('everything while nothing is written', () {
      expect(matchingNoteSuggestions(all, ''), all);
      expect(matchingNoteSuggestions(all, '   '), all);
    });

    test('everything when the note is exactly one of them (to switch)', () {
      expect(matchingNoteSuggestions(all, 'netflix'), all);
    });

    test('only the ones that contain what is being typed', () {
      expect(matchingNoteSuggestions(all, 'ne'), ['Netflix']);
      expect(matchingNoteSuggestions(all, 'JUAN'), ['Café Juan']);
      expect(matchingNoteSuggestions(all, 'cafe'), ['Café Juan']);
    });

    test('nothing when what is typed matches none', () {
      expect(matchingNoteSuggestions(all, 'Netflix mensual'), isEmpty);
    });
  });

  group('in the new movement flow', () {
    final history = [
      move('Almuerzo', category: 'food', at: DateTime.utc(2026, 10, 3)),
      move('Almuerzo', category: 'food', at: DateTime.utc(2026, 10, 2)),
      move('Pizza', category: 'food', at: DateTime.utc(2026, 10, 1)),
      move('Fantasma', category: 'food', cancelled: true),
      move('Una nota que es una frase demasiado larga', category: 'food'),
      move('Uber', category: 'transport'),
    ];
    late HistoryMovements repository;

    const canvas = ValueKey('note-suggestions-canvas');

    setUpAll(() async {
      final fonts = FontLoader('Gabarito')
        ..addFont(rootBundle.load('assets/fonts/Gabarito-Regular.ttf'));
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await fonts.load();
      await icons.load();
    });

    Future<void> open(
      WidgetTester tester,
      List<Movement> items, {
      Brightness brightness = Brightness.light,
      Map<String, List<String>>? server,
      bool fill = true,
    }) async {
      repository = HistoryMovements(items)..serverNotes = server;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: canvas,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: pistoTheme(brightness),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showQuickAdd(
                      context,
                      workspace: space,
                      finance: FlowFinance(),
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
      if (fill) await fillMovement(tester, amount: '25');
    }

    /// Con `--dart-define=NOTE_CAPTURES=<carpeta>` guarda la imagen para
    /// revisarla; sin él no hace nada.
    Future<void> capture(WidgetTester tester, String name) async {
      const directory = String.fromEnvironment('NOTE_CAPTURES');
      if (directory.isEmpty) return;
      await tester.runAsync(() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(canvas),
        );
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(directory).create(recursive: true);
        await File('$directory/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    /// Una nota que se ofrece bajo el importe.
    Finder chip(String label) => find.byKey(noteSuggestionKey(label));

    /// La misma, mientras se escribe la nota.
    Finder choice(String label) => find.widgetWithText(ChoiceChip, label);
    final pill = find.byKey(movementNoteKey);

    /// Lo que dice el botón de la nota.
    String noted(WidgetTester tester) => tester
        .widget<Text>(find.descendant(of: pill, matching: find.byType(Text)))
        .data!;

    Future<void> pick(WidgetTester tester, String label) async {
      await tester.ensureVisible(chip(label));
      await tester.pumpAndSettle();
      await tester.tap(chip(label));
      await tester.pumpAndSettle();
    }

    final noteField = find.widgetWithText(TextField, 'Nota');
    String noteText(WidgetTester tester) =>
        tester.widget<TextField>(noteField).controller!.text;

    testWidgets('a category offers what was noted in it, under the amount', (
      tester,
    ) async {
      await open(tester, history);
      await capture(tester, 'notes-light');
      expect(chip('Almuerzo'), findsOneWidget);
      expect(chip('Pizza'), findsOneWidget);
      // En la misma fila que la fecha y la nota: no ocupan más alto.
      expect(
        tester.getCenter(chip('Almuerzo')).dy,
        closeTo(tester.getCenter(pill).dy, 1),
      );
      // Ni lo anulado, ni las frases largas, ni lo de otras categorías.
      expect(find.text('Fantasma'), findsNothing);
      expect(find.textContaining('frase demasiado larga'), findsNothing);
      expect(find.text('Uber'), findsNothing);
      expect(noted(tester), 'Añadir nota');
      expect(noteField, findsNothing);
    });

    testWidgets('one tap fills the note, which is saved as it is', (
      tester,
    ) async {
      await open(tester, history);
      await pick(tester, 'Pizza');
      await capture(tester, 'notes-chosen-light');
      expect(noted(tester), 'Pizza');
      // Ya puesta no se ofrece; las otras sí, para cambiar de idea.
      expect(chip('Pizza'), findsNothing);
      expect(chip('Almuerzo'), findsOneWidget);
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(repository.saves.single['note'], 'Pizza');
    });

    testWidgets('its × clears it and offers it again', (tester) async {
      await open(tester, history);
      await pick(tester, 'Pizza');
      await tester.tap(find.byTooltip('Quitar nota'));
      await tester.pumpAndSettle();
      expect(noted(tester), 'Añadir nota');
      expect(chip('Pizza'), findsOneWidget);
    });

    testWidgets('another one replaces the chosen one', (tester) async {
      await open(tester, history);
      await pick(tester, 'Pizza');
      await pick(tester, 'Almuerzo');
      expect(noted(tester), 'Almuerzo');
      expect(chip('Pizza'), findsOneWidget);
    });

    testWidgets(
      'typing narrows the suggestions, and a custom note hides them',
      (tester) async {
        await open(tester, history);
        await tester.tap(pill);
        await tester.pumpAndSettle();
        expect(find.text('Anotado antes'), findsOneWidget);
        await tester.enterText(noteField, 'piz');
        await tester.pumpAndSettle();
        expect(choice('Pizza'), findsOneWidget);
        expect(choice('Almuerzo'), findsNothing);
        // Tocar la que queda completa lo que se estaba escribiendo.
        await tester.tap(choice('Pizza'));
        await tester.pumpAndSettle();
        expect(noteText(tester), 'Pizza');
        // Una nota propia no se pisa: sin coincidencias no hay sugerencias.
        await tester.enterText(noteField, 'Pizza con amigos');
        await tester.pumpAndSettle();
        expect(find.text('Anotado antes'), findsNothing);
        expect(noteText(tester), 'Pizza con amigos');
        // «Listo» vuelve al teclado de la hoja, con la nota puesta.
        await tester.tap(find.byTooltip('Listo'));
        await tester.pumpAndSettle();
        expect(noteField, findsNothing);
        expect(find.byType(AmountKeypad), findsOneWidget);
        expect(noted(tester), 'Pizza con amigos');
        expect(chip('Pizza'), findsNothing);
      },
    );

    testWidgets('with the keyboard up they stay above the buttons', (
      tester,
    ) async {
      await open(tester, history);
      await tester.tap(pill);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      await capture(tester, 'notes-keyboard-light');
      addTearDown(tester.view.resetViewInsets);
      // Un solo teclado a la vez.
      expect(find.byType(AmountKeypad), findsNothing);
      final buttons = tester.getTopLeft(
        find.widgetWithText(FilledButton, 'Guardar gasto'),
      );
      for (final label in ['Almuerzo', 'Pizza']) {
        final rect = tester.getRect(choice(label));
        expect(rect.top, greaterThan(0), reason: label);
        expect(rect.bottom, lessThanOrEqualTo(buttons.dy), reason: label);
      }
      expect(
        tester.getRect(noteField).bottom,
        lessThanOrEqualTo(buttons.dy),
        reason: 'se ve lo que se escribe',
      );
      expect(tester.getRect(amountField).top, greaterThan(0));
      // Y se pueden tocar de verdad (no hay nada encima).
      await tester.tap(choice('Pizza'));
      await tester.pumpAndSettle();
      expect(noteText(tester), 'Pizza');
    });

    group('with the server', () {
      testWidgets('its answer, from the whole history, replaces the local one', (
        tester,
      ) async {
        await open(
          tester,
          history,
          server: {
            // «Pupusas» salió de los últimos movimientos; «Pizza» ya no cuenta.
            'expense|food': ['Pupusas', 'Almuerzo'],
          },
        );
        expect(chip('Pupusas'), findsOneWidget);
        expect(chip('Almuerzo'), findsOneWidget);
        expect(chip('Pizza'), findsNothing);
        expect(repository.suggestionCalls, [('expense', 'food')]);
        await pick(tester, 'Pupusas');
        await tester.tap(find.text('Guardar gasto'));
        await tester.pumpAndSettle();
        expect(repository.saves.single['note'], 'Pupusas');
      });

      testWidgets(
        'asks once per category, however much you go back and forth',
        (tester) async {
          await open(
            tester,
            history,
            server: {
              'expense|food': ['Pupusas'],
            },
          );
          // Volver a tocar la misma categoría no pregunta otra vez.
          final food = find.byKey(const ValueKey('movement-category-food'));
          await tester.ensureVisible(food);
          await tester.tap(food);
          await tester.pumpAndSettle();
          expect(chip('Pupusas'), findsOneWidget);
          expect(repository.suggestionCalls, hasLength(1));
        },
      );

      testWidgets('no answer falls back to the recent movements', (
        tester,
      ) async {
        // Servidor antiguo (404) o sin conexión: la hoja no se entera.
        await open(tester, history);
        expect(repository.suggestionCalls, isNotEmpty);
        expect(chip('Almuerzo'), findsOneWidget);
        expect(chip('Pizza'), findsOneWidget);
        expect(find.textContaining('No encontrado'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an empty answer means there is nothing to offer', (
        tester,
      ) async {
        // El servidor ve todo el historial: si dice que no hay, no hay.
        await open(tester, history, server: {'expense|food': []});
        expect(chip('Almuerzo'), findsNothing);
        expect(chip('Pizza'), findsNothing);
      });

      testWidgets('after saving and adding another it asks again', (
        tester,
      ) async {
        await open(
          tester,
          history,
          server: {
            'expense|food': ['Pupusas'],
          },
        );
        await pick(tester, 'Pupusas');
        await tester.tap(find.text('Y otro'));
        await tester.pumpAndSettle();
        expect(repository.saves.single['note'], 'Pupusas');
        // Lo anotado ya cuenta: el servidor responde con la lista nueva.
        repository.serverNotes = {
          'expense|food': ['Pupusas', 'Tacos'],
        };
        await fillMovement(tester, amount: '30');
        expect(repository.suggestionCalls, hasLength(2));
        expect(chip('Tacos'), findsOneWidget);
        // La nota del movimiento anterior no se arrastra.
        expect(noted(tester), 'Añadir nota');
        expect(chip('Pupusas'), findsOneWidget);
      });

      testWidgets('a transfer has no category: it asks for transfers', (
        tester,
      ) async {
        await open(
          tester,
          history,
          fill: false,
          server: {
            'transfer|': ['Pago de tarjeta'],
          },
        );
        await tester.tap(find.text('Transferencia'));
        await typeAmount(tester, '20');
        final bank = find.descendant(
          of: find.byKey(const ValueKey('transfer-destinations')),
          matching: find.byKey(accountMiniCardKey('bank')),
        );
        await tester.ensureVisible(bank);
        await tester.tap(bank);
        await tester.pumpAndSettle();
        expect(repository.suggestionCalls, [('transfer', null)]);
        expect(chip('Pago de tarjeta'), findsOneWidget);
        // Las notas de los gastos no se cuelan.
        expect(chip('Almuerzo'), findsNothing);
      });
    });

    testWidgets('without notes in the category nothing is offered', (
      tester,
    ) async {
      await open(tester, [move('', category: 'food')]);
      expect(find.text('Anotado antes'), findsNothing);
      expect(find.text('Añadir nota'), findsOneWidget);
    });

    testWidgets('they are locked once a save needs to be retried as it was', (
      tester,
    ) async {
      await open(tester, history);
      await pick(tester, 'Pizza');
      // Respuesta incierta: el mismo movimiento se reintenta sin cambios, así
      // que la nota ya no se puede tocar.
      repository.fail = true;
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsOneWidget);
      expect(chip('Almuerzo'), findsNothing);
      expect(find.byTooltip('Quitar nota'), findsNothing);
      await tester.tap(pill, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(noteField, findsNothing);
      expect(noted(tester), 'Pizza');
    });
  });
}
