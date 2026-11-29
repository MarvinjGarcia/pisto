import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/statistics/category_notes_sheet.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';

import 'statistics_test.dart' show FakeStatistics, emptyNotes;
import 'widget_test.dart' show FakeAuth;
import 'package:money_manager/core/widgets/pisto_loader.dart';

CategoryTotal food({String amount = '70000', int count = 11}) => CategoryTotal({
  'currency': 'HNL',
  'kind': 'expense',
  'id': 'streaming',
  'name': 'Streaming',
  'amount': amount,
  'count': count,
});

const category = Category(
  id: 'streaming',
  name: 'Streaming',
  kind: 'expense',
  color: '#6583a1',
  icon: 'tv',
  archived: false,
);

Map<String, dynamic> notes() => {
  'items': [
    {'note': 'Netflix', 'amount': '29800', 'count': 2},
    {'note': 'Disney+', 'amount': '12000', 'count': 1},
    {'note': 'Spotify', 'amount': '9900', 'count': 1},
  ],
  'unnamed': {'amount': '1200', 'count': 2},
  'rest': {'amount': '17100', 'count': 5},
  'total': {'amount': '70000', 'count': 11},
};

void main() {
  const canvas = ValueKey('notes-canvas');
  late FakeStatistics repository;

  setUpAll(() async {
    final fonts = FontLoader('Figtree')
      ..addFont(rootBundle.load('assets/fonts/Figtree-Regular.ttf'));
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await fonts.load();
    await icons.load();
  });
  setUp(() => repository = FakeStatistics());

  Future<void> open(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    double scale = 1,
    bool hidden = false,
    VoidCallback? onOpenMovements,
    Size size = const Size(390, 844),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: canvas,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: pistoTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showCategoryNotes(
                    context,
                    repository: repository,
                    workspace: 'ws',
                    row: food(),
                    category: category,
                    color: const Color(0xFF6583A1),
                    filters: const {
                      'from': '2026-10-01',
                      'to': '2026-10-31',
                      'kind': 'expense',
                      'categoryId': 'streaming',
                      'currency': 'HNL',
                    },
                    period: '1 oct – 31 oct',
                    hidden: hidden,
                    onOpenMovements: onOpenMovements,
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
    // Mientras carga, el indicador no deja de girar: no se puede «asentar».
    settle
        ? await tester.pumpAndSettle()
        : await tester.pump(const Duration(milliseconds: 500));
  }

  /// Con `--dart-define=NOTES_CAPTURES=<carpeta>` guarda la imagen para
  /// revisarla; sin él no hace nada.
  Future<void> capture(WidgetTester tester, String name) async {
    const directory = String.fromEnvironment('NOTES_CAPTURES');
    if (directory.isEmpty) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(canvas),
      );
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File(
        '$directory/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  group('model', () {
    test('reads exact amounts and tells whether there is any detail', () {
      final data = CategoryNotes({
        ...notes(),
        'items': [
          {'note': 'Cobro', 'amount': '900719925474099101', 'count': 1},
        ],
      });
      expect(data.items.single.note, 'Cobro');
      expect(data.items.single.amount, BigInt.parse('900719925474099101'));
      expect(data.unnamed.note, isNull);
      expect(data.rest.count, 5);
      expect(data.total.amount, BigInt.from(70000));
      expect(data.hasDetail, isTrue);
      // Solo notas sin nombre: no hay detalle que mostrar.
      expect(
        CategoryNotes({
          ...emptyNotes(),
          'unnamed': {'amount': '500', 'count': 1},
        }).hasDetail,
        isFalse,
      );
      // Solo lo que no cupo en la lista cuenta como detalle.
      expect(
        CategoryNotes({
          ...emptyNotes(),
          'rest': {'amount': '500', 'count': 1},
        }).hasDetail,
        isTrue,
      );
    });
  });

  group('repository', () {
    test('sends every filter and reads the answer', () async {
      final auth = FakeAuth('user');
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: auth,
        transport: MockClient((request) async {
          requests.add(request);
          return http.Response(jsonEncode(notes()), 200);
        }),
      );
      final result = await ApiStatisticsRepository(api).categoryNotes('ws', {
        'from': '2026-10-01',
        'to': '2026-10-31',
        'kind': 'expense',
        'categoryId': 'c1',
        'currency': 'HNL',
        'accountId': 'bank',
      });
      expect(result.items.map((item) => item.note), [
        'Netflix',
        'Disney+',
        'Spotify',
      ]);
      expect(requests.single.method, 'GET');
      expect(
        requests.single.url.path,
        endsWith('/workspaces/ws/statistics/category-notes'),
      );
      expect(requests.single.url.queryParameters, {
        'from': '2026-10-01',
        'to': '2026-10-31',
        'kind': 'expense',
        'categoryId': 'c1',
        'currency': 'HNL',
        'accountId': 'bank',
      });
      api.dispose();
      await auth.events.close();
    });
  });

  group('sheet', () {
    for (final brightness in Brightness.values) {
      testWidgets('lists the notes in ${brightness.name}', (tester) async {
        repository.notesResponse = notes();
        await open(tester, brightness: brightness, onOpenMovements: () {});
        await capture(tester, '${brightness.name}-notes');
        for (final text in [
          'Streaming',
          'Netflix',
          'L 298.00',
          '42.6 % · 2 veces',
          'Disney+',
          'Spotify',
          'Otros',
          'Sin detalle',
          'Ver los 11 movimientos',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('hides the amounts when the totals are hidden', (
      tester,
    ) async {
      repository.notesResponse = notes();
      await open(tester, hidden: true, onOpenMovements: () {});
      expect(find.text('L 298.00'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      // Las partes y las veces no son importes: se siguen viendo.
      expect(find.text('42.6 % · 2 veces'), findsOneWidget);
    });

    testWidgets('the movements button closes the sheet and reports', (
      tester,
    ) async {
      repository.notesResponse = notes();
      var opened = 0;
      await open(tester, onOpenMovements: () => opened++);
      await tester.tap(find.text('Ver los 11 movimientos'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(find.byType(CategoryNotesSheet), findsNothing);
    });

    testWidgets('without a way to open movements there is no button', (
      tester,
    ) async {
      repository.notesResponse = notes();
      await open(tester);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('an empty category explains itself', (tester) async {
      await open(tester, onOpenMovements: () {});
      await capture(tester, 'light-empty');
      expect(find.textContaining('Todavía no hay detalles'), findsOneWidget);
    });

    testWidgets('closing it before the answer arrives is harmless', (
      tester,
    ) async {
      final gate = repository.notesGate = Completer<CategoryNotes>();
      await open(tester, onOpenMovements: () {}, settle: false);
      expect(find.byType(PistoLoader), findsOneWidget);
      await tester.tapAt(const Offset(10, 60));
      await tester.pumpAndSettle();
      expect(find.byType(CategoryNotesSheet), findsNothing);
      gate.complete(CategoryNotes(notes()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('large text on a small phone keeps everything reachable', (
      tester,
    ) async {
      repository.notesResponse = notes();
      await open(
        tester,
        scale: 2,
        size: const Size(320, 640),
        onOpenMovements: () {},
      );
      await capture(tester, 'light-large-text');
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Ver los 11 movimientos'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(CategoryNotesSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Ver los 11 movimientos'), findsOneWidget);
    });
  });
}
