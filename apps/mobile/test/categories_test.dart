import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/title_bar.dart';
import 'package:money_manager/features/categories/categories_screen.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_detail_screen.dart';
import 'package:money_manager/features/categories/category_form.dart';
import 'package:money_manager/features/categories/category_organizer.dart';
import 'package:money_manager/features/categories/icon_choices.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movements_preset.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'catalog_test.dart' show CatalogFake, viewer, workspace;
import 'movements_test.dart' show FakeMovements;
import 'presentation_test.dart' show category;
import 'statistics_test.dart' show FakeStatistics;
import 'more_screen_test.dart' show loadFonts;

/// Un servidor que puede tardar, fallar o guardar sin que llegue la respuesta.
class Server extends CatalogFake {
  /// Lo que falla al guardar, en orden; nulo es que esa vez sí contesta.
  final saveErrors = <Object?>[];
  Object? archiveError, listError;

  /// Guarda aunque no conteste.
  bool lost = false;
  Completer<void>? slowList, slowSave;
  int reads = 0;

  @override
  Future<List<Category>> categories(String workspaceId) async {
    reads++;
    final now = await super.categories(workspaceId);
    await slowList?.future;
    if (listError != null) throw listError!;
    return now;
  }

  @override
  Future<Category> saveCategory(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async {
    final error = saveErrors.isEmpty ? null : saveErrors.removeAt(0);
    if (error != null && !lost) {
      writes.add((
        module: 'categories',
        workspace: workspaceId,
        id: id,
        body: Map.of(data),
      ));
      throw error;
    }
    final saved = await super.saveCategory(workspaceId, data, id: id);
    await slowSave?.future;
    if (error != null) throw error;
    return saved;
  }

  @override
  Future<Category> archiveCategory(
    String workspaceId,
    String id,
    bool archived,
  ) async {
    if (archiveError != null) throw archiveError!;
    return super.archiveCategory(workspaceId, id, archived);
  }
}

/// Un importe largo, que es el que no cabe con letra grande.
class Moves extends FakeMovements {
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    final page = await super.movements(workspace, query);
    for (final movement in page.items) {
      movement.entries.first['amount_minor'] = '-12345678';
    }
    return page;
  }
}

typedef Spent = (
  String? id,
  String name,
  String amount,
  int count,
  String currency,
  String kind,
);

/// Lo de diciembre y lo que había el 28 de noviembre.
class Month extends FakeStatistics {
  List<Spent> now = [], before = [];
  bool failMonth = false;
  Completer<void>? slow;

  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    requests.add(Map.of(filters));
    await slow?.future;
    if (failMonth) throw const ApiException('Sin conexión.', status: 503);
    final rows = filters['from'] == '2026-12-01' ? now : before;
    BigInt sum(String currency, String kind) => rows
        .where((r) => r.$5 == currency && r.$6 == kind)
        .fold(BigInt.zero, (sum, r) => sum + BigInt.parse(r.$3));
    return Statistics({
      'timezone': 'America/Tegucigalpa',
      'from': filters['from'],
      'to': filters['to'],
      'granularity': 'month',
      'totals': [
        for (final code in {for (final r in rows) r.$5})
          {
            'currency': code,
            'income': '${sum(code, 'income')}',
            'expense': '${sum(code, 'expense')}',
            'net': '${sum(code, 'income') - sum(code, 'expense')}',
            'count': 1,
          },
      ],
      'series': <Map<String, dynamic>>[],
      'categories': [
        for (final (id, name, amount, count, currency, kind) in rows)
          {
            'currency': currency,
            'kind': kind,
            'id': id,
            'name': name,
            'amount': amount,
            'count': count,
          },
      ],
    });
  }
}

const offline = ApiException('Sin respuesta', status: 503);
final day = DateTime(2026, 12, 28, 10);

void main() {
  late Server server;
  late Month month;
  late FakeMovements movements;
  late MemoryUsageStore usage;
  late List<MovementsPreset> presets;
  late int changes;

  setUpAll(loadFonts);
  setUp(() {
    server = Server()
      ..categoryRows.addAll([
        category('food', 'Comida', icon: 'utensils', color: '#d9622b'),
        category('car', 'Transporte', icon: 'car', color: '#2f6fb3'),
        category('home', 'Vivienda', icon: 'house', color: '#8a6a1f'),
        category('pay', 'Salario', kind: 'income', icon: 'banknote'),
        category('gym', 'Gimnasio', icon: 'dumbbell', archived: true),
      ]);
    month = Month()
      ..now = [
        ('car', 'Transporte', '234000', 12, 'HNL', 'expense'),
        ('food', 'Comida', '642000', 31, 'HNL', 'expense'),
        ('pay', 'Salario', '3200000', 2, 'HNL', 'income'),
      ]
      ..before = [('car', 'Transporte', '203000', 9, 'HNL', 'expense')];
    movements = Moves();
    usage = MemoryUsageStore();
    presets = [];
    changes = 0;
  });

  Future<void> render(
    WidgetTester tester, {
    Workspace space = workspace,
    PrivacyController? privacy,
    double width = 390,
    double scale = 1,
    bool figures = true,
    bool settle = true,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      theme: pistoTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PistoPage(
                    child: CategoriesScreen(
                      repository: server,
                      workspace: space,
                      statistics: figures ? month : null,
                      movements: figures ? movements : null,
                      usage: usage,
                      clock: () => day,
                      onChanged: () => changes++,
                      onOpenMovements: presets.add,
                    ),
                  ),
                ),
              ),
              child: const Text('Entrar'),
            ),
          ),
        ),
      ),
    );
    // Desde cero, también al abrirla por segunda vez en una prueba.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      privacy == null ? app : PrivacyScope(controller: privacy, child: app),
    );
    await tester.tap(find.text('Entrar'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).last, text);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  group('the list', () {
    testWidgets('says what went to each one this month, most first', (
      tester,
    ) async {
      await render(tester);
      expect(month.requests.single, {
        'from': '2026-12-01',
        'to': '2026-12-28',
        'granularity': 'month',
      });
      expect(find.text('L 8,760.00'), findsOneWidget);
      expect(find.text('L 32,000.00'), findsOneWidget);
      expect(find.text('31 movimientos'), findsOneWidget);
      expect(top(tester, 'En diciembre'), lessThan(top(tester, 'Comida')));
      expect(top(tester, 'Comida'), lessThan(top(tester, 'Transporte')));
      // Lo que no se usó va aparte, y las archivadas, plegadas.
      final idle = top(tester, 'Sin usar en diciembre');
      expect(top(tester, 'Transporte'), lessThan(idle));
      expect(top(tester, 'Vivienda'), greaterThan(idle));
      expect(find.text('Gimnasio'), findsNothing);
      expect(find.text('Salario'), findsNothing);
      await tap(tester, find.text('Ingresos'));
      expect(find.text('Salario'), findsOneWidget);
      expect(find.text('Comida'), findsNothing);
      expect(find.text('1 archivada'), findsNothing);
    });

    testWidgets('the order is by amount, not by name', (tester) async {
      month.now.add(('home', 'Vivienda', '900000', 1, 'HNL', 'expense'));
      await render(tester);
      expect(top(tester, 'Vivienda'), lessThan(top(tester, 'Comida')));
      expect(find.textContaining('Sin usar'), findsNothing);
    });

    testWidgets('masks the money when totals are hidden', (tester) async {
      final privacy = PrivacyController()..setHideTotals(true);
      addTearDown(privacy.dispose);
      month.now.add(('car', 'Transporte', '2000', 1, 'USD', 'expense'));
      await render(tester, privacy: privacy);
      expect(find.text(maskedAmount), findsNWidgets(4));
      expect(find.textContaining('L '), findsNothing);
      expect(find.textContaining(r'$'), findsNothing);
      await tap(tester, find.text('Transporte'));
      expect(find.textContaining('L 2,340'), findsNothing);
      expect(find.textContaining('que al 28'), findsNothing);
    });

    testWidgets('keeps other currencies and what has no category apart', (
      tester,
    ) async {
      month.now.addAll([
        ('car', 'Transporte', '2000', 1, 'USD', 'expense'),
        ('home', 'Vivienda', '500000', 1, 'USD', 'expense'),
        (null, 'Sin categoría', '10000', 2, 'HNL', 'expense'),
      ]);
      await render(tester);
      expect(find.text(r'13 movimientos · más $20.00'), findsOneWidget);
      expect(find.text(r'$5,000.00'), findsOneWidget);
      // Un número mayor en otra moneda no la pone por delante.
      expect(top(tester, 'Transporte'), lessThan(top(tester, 'Vivienda')));
      expect(find.text('L 8,860.00'), findsOneWidget);
      // No hay nada que abrir.
      await tap(tester, find.text('Sin categoría'));
      expect(find.byType(CategoryDetailScreen), findsNothing);
    });

    testWidgets('works by name when the month cannot be read', (tester) async {
      month.failMonth = true;
      await render(tester);
      expect(find.textContaining('No pudimos cargar lo de este mes'), findsOne);
      expect(top(tester, 'Comida'), lessThan(top(tester, 'Transporte')));
      expect(find.textContaining('Sin usar'), findsNothing);
      month.failMonth = false;
      await tester.drag(find.byType(ListView), const Offset(0, 500));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('L 6,420.00'), findsOneWidget);
      expect(find.textContaining('No pudimos'), findsNothing);
    });

    testWidgets('does not wait forever for the month', (tester) async {
      month.slow = Completer();
      await render(tester, settle: false);
      // Enseñarla ya y ordenarla después la movería bajo el dedo.
      expect(find.text('Comida'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Comida'), findsOneWidget);
      month.slow!.complete();
      await tester.pumpAndSettle();
      expect(find.text('L 6,420.00'), findsOneWidget);
    });

    testWidgets('an archived one opens and can be restored', (tester) async {
      await render(tester);
      await tap(tester, find.text('1 archivada'));
      await tap(tester, find.text('Gimnasio'));
      expect(find.byTooltip('Editar categoría'), findsNothing);
      expect(find.text('Archivar categoría'), findsNothing);
      await tap(tester, find.text('Restaurar categoría'));
      expect(find.text('«Gimnasio» restaurada.'), findsOneWidget);
      await back(tester);
      expect(find.text('1 archivada'), findsNothing);
      expect(find.text('Gimnasio'), findsOneWidget);
      expect(changes, 1);
    });

    testWidgets('with everything archived, they are in sight', (tester) async {
      server.categoryRows.removeWhere((c) => !c.archived);
      await render(tester);
      expect(find.text('Gimnasio'), findsOneWidget);
      await tap(tester, find.text('Ingresos'));
      expect(find.text('No tienes categorías de ingresos.'), findsOneWidget);
    });

    testWidgets('a viewer looks inside but changes nothing', (tester) async {
      server.categoryRows.add(category('odd', 'Xyzzy'));
      await render(tester, space: viewer);
      expect(find.text('Solo lectura'), findsOneWidget);
      expect(find.byTooltip('Nueva categoría'), findsNothing);
      expect(find.textContaining('sin icono propio'), findsNothing);
      await tap(tester, find.text('Transporte'));
      expect(find.byType(CategoryDetailScreen), findsOneWidget);
      expect(find.byTooltip('Editar categoría'), findsNothing);
      expect(find.text('Archivar categoría'), findsNothing);
    });

    testWidgets('with no categories it guides to the first one', (
      tester,
    ) async {
      server.categoryRows.clear();
      await render(tester);
      expect(find.text('Aún no tienes categorías'), findsOneWidget);
      await tap(tester, find.text('Crear mi primera categoría'));
      expect(find.byType(CategoryForm), findsOneWidget);
      await tap(tester, find.text('Cancelar'));
      await render(tester, space: viewer);
      expect(find.text('Crear mi primera categoría'), findsNothing);
    });
  });

  group('searching', () {
    setUp(() {
      server.categoryRows.addAll([
        for (var i = 0; i < 40; i++) category('c$i', 'Cosa $i', icon: 'heart'),
      ]);
    });

    testWidgets('looks everywhere, archived ones too', (tester) async {
      await render(tester);
      await tap(tester, find.byTooltip('Buscar categoría'));
      await write(tester, 'sala');
      expect(find.text('Salario'), findsOneWidget);
      expect(find.text('Comida'), findsNothing);
      await write(tester, 'gimn');
      expect(find.text('Gimnasio'), findsOneWidget);
      expect(find.text('Archivadas'), findsOneWidget);
      await write(tester, 'vete');
      expect(find.text('No hay ninguna con «vete»'), findsOneWidget);
      // «Atrás» cierra el buscador, no la pantalla.
      await back(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Comida'), findsOneWidget);
    });

    testWidgets('what is written stays when scrolling', (tester) async {
      await render(tester);
      await tap(tester, find.byTooltip('Buscar categoría'));
      await write(tester, 'cosa');
      await tester.drag(find.byType(ListView), const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'cosa',
      );
      expect(find.text('Comida'), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('what is missing can be created with that name', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.byTooltip('Buscar categoría'));
      await write(tester, 'veterinario');
      await tap(tester, find.text('Crear «Veterinario»'));
      await tap(tester, find.text('Crear'));
      expect(server.writes.single.body, containsPair('name', 'Veterinario'));
      expect(server.writes.single.body, containsPair('icon', 'paw-print'));
      expect(find.text('Categoría creada.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('is only there when there are many', (tester) async {
      server.categoryRows.removeWhere((c) => c.id.startsWith('c0'));
      server.categoryRows.removeRange(5, server.categoryRows.length);
      await render(tester);
      expect(find.byTooltip('Buscar categoría'), findsNothing);
    });
  });

  group('the banner about missing icons', () {
    testWidgets('can be put away for good, but not for new ones', (
      tester,
    ) async {
      server.categoryRows.addAll([
        category('a', 'Gasolina'),
        category('b', 'Cine', icon: null),
        category('d', 'Vieja', archived: true),
      ]);
      await render(tester);
      expect(find.text('2 categorías sin icono propio'), findsOneWidget);
      await tap(tester, find.byTooltip('Dejarlas así'));
      expect(find.textContaining('sin icono propio'), findsNothing);
      await render(tester);
      expect(find.textContaining('sin icono propio'), findsNothing);
      server.categoryRows.add(category('e', 'Ropa'));
      await render(tester);
      expect(find.text('1 categoría sin icono propio'), findsOneWidget);
    });

    testWidgets('does not nag about one just left without an icon', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.byTooltip('Nueva categoría'));
      await write(tester, 'Xyzzy');
      await tap(tester, find.text('Crear'));
      expect(server.writes.single.body, containsPair('icon', 'tag'));
      expect(find.text('Xyzzy'), findsOneWidget);
      expect(find.textContaining('sin icono propio'), findsNothing);
    });

    testWidgets('looking at the organizer and leaving reloads nothing', (
      tester,
    ) async {
      server.categoryRows.add(category('a', 'Gasolina'));
      await render(tester);
      await tap(tester, find.text('1 categoría sin icono propio'));
      expect(find.byType(CategoryOrganizerScreen), findsOneWidget);
      final reads = server.reads;
      await back(tester);
      expect(find.byType(CategoryOrganizerScreen), findsNothing);
      expect(server.reads, reads);
      expect(changes, 0);
    });
  });

  group('organizing', () {
    setUp(() {
      server.categoryRows.addAll([
        category('a', 'Gasolina'),
        category('b', 'Cine'),
      ]);
    });

    testWidgets('leaving while it saves finishes that one and says so', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.text('2 categorías sin icono propio'));
      server.slowSave = Completer();
      await tester.tap(find.text('Aplicar 2 cambios'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Terminando la que va…'), findsOneWidget);
      server.slowSave!.complete();
      server.slowSave = null;
      await tester.pumpAndSettle();
      expect(find.byType(CategoryOrganizerScreen), findsNothing);
      expect(server.writes, hasLength(1));
      expect(find.text('Se actualizó 1 de 2 categorías.'), findsOneWidget);
      expect(find.text('1 categoría sin icono propio'), findsOneWidget);
      expect(changes, 1);
    });

    testWidgets('touching one that failed tries it again', (tester) async {
      await render(tester);
      await tap(tester, find.text('2 categorías sin icono propio'));
      server.saveErrors.addAll([offline, offline]);
      await tester.tap(find.text('Aplicar 2 cambios'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos guardarlo'), findsNWidgets(2));
      await tap(tester, find.text('Gasolina'));
      expect(find.byType(IconChoices), findsNothing);
      expect(server.writes, hasLength(3));
      // La otra sigue pendiente: la pantalla no se cierra.
      expect(find.text('Gasolina'), findsNothing);
      expect(find.text('Cine'), findsOneWidget);
      await tap(tester, find.text('Cine'));
      expect(find.byType(CategoryOrganizerScreen), findsNothing);
      expect(find.text('Se actualizaron 2 categorías.'), findsOneWidget);
    });
  });

  group('the form', () {
    testWidgets('closing with something typed asks first', (tester) async {
      await render(tester);
      await tap(tester, find.byTooltip('Nueva categoría'));
      expect(
        tester.widget<TextField>(find.byType(TextField)).autofocus,
        isTrue,
      );
      await write(tester, 'Mascotas');
      await back(tester);
      expect(find.text('¿Descartar cambios?'), findsOneWidget);
      await tap(tester, find.text('Seguir editando'));
      expect(find.text('Mascotas'), findsOneWidget);
      await tap(tester, find.text('Cancelar'));
      await tap(tester, find.text('Descartar'));
      expect(find.byType(CategoryForm), findsNothing);
      expect(server.writes, isEmpty);
      expect(changes, 0);
      // Sin nada escrito no pregunta.
      await tap(tester, find.byTooltip('Nueva categoría'));
      await tap(tester, find.text('Cancelar'));
      expect(find.byType(CategoryForm), findsNothing);
    });

    testWidgets('warns about a name already in use, but allows it', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.byTooltip('Nueva categoría'));
      await write(tester, ' comida ');
      expect(
        find.text('Ya tienes «Comida». Si la creas, habrá dos iguales.'),
        findsOneWidget,
      );
      expect(find.text('Restaurar'), findsNothing);
      // La de gastos no estorba a una de ingresos.
      await tap(tester, find.widgetWithText(ChoiceChip, 'Ingreso'));
      expect(find.textContaining('Ya tienes'), findsNothing);
      await tap(tester, find.widgetWithText(ChoiceChip, 'Gasto'));
      await tap(tester, find.text('Crear'));
      expect(server.writes, hasLength(1));
    });

    testWidgets('offers back an archived one instead of a second one', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.byTooltip('Nueva categoría'));
      await write(tester, 'Gimnasio');
      expect(find.text('Ya tienes «Gimnasio», archivada.'), findsOneWidget);
      await tap(tester, find.text('Restaurar'));
      expect(find.byType(CategoryForm), findsNothing);
      expect(server.writes, isEmpty);
      expect(server.archives, 1);
      expect(find.text('Categoría restaurada.'), findsOneWidget);
      expect(find.text('Gimnasio'), findsOneWidget);
    });

    testWidgets('a doubt while creating only repeats the same', (tester) async {
      await render(tester);
      server
        ..lost = true
        ..saveErrors.addAll([
          offline,
          const ApiException('Demasiados intentos.', status: 429),
          null,
        ]);
      await tap(tester, find.byTooltip('Nueva categoría'));
      await write(tester, 'Mascotas');
      await tap(tester, find.text('Crear'));
      bool locked() =>
          tester.widget<TextField>(find.byType(TextField)).enabled == false;
      expect(locked(), isTrue);
      // Un «espera un poco» no aclara la duda: con otros datos chocaría.
      await tap(tester, find.text('Reintentar'));
      expect(find.text('Demasiados intentos.'), findsOneWidget);
      expect(locked(), isTrue);
      await tap(tester, find.text('Reintentar'));
      expect(find.byType(CategoryForm), findsNothing);
      expect({for (final w in server.writes) '${w.body}'}, hasLength(1));
      expect(
        server.categoryRows.where((c) => c.name == 'Mascotas'),
        hasLength(1),
      );
    });

    testWidgets('leaving with that doubt looks at what there is', (
      tester,
    ) async {
      await render(tester);
      server
        ..lost = true
        ..saveErrors.add(offline);
      await tap(tester, find.byTooltip('Nueva categoría'));
      await write(tester, 'Mascotas');
      await tap(tester, find.text('Crear'));
      await tap(tester, find.text('Cancelar'));
      expect(find.textContaining('No sabemos si «Mascotas»'), findsOneWidget);
      await tap(tester, find.text('Descartar'));
      expect(find.text('Mascotas'), findsOneWidget);
      expect(changes, 1);
    });

    testWidgets('a refused name can be corrected', (tester) async {
      await render(tester);
      server.saveErrors.add(
        const ApiException('Ese nombre no vale.', status: 400),
      );
      await tap(tester, find.byTooltip('Nueva categoría'));
      await write(tester, 'Mal');
      await tap(tester, find.text('Crear'));
      expect(find.text('Ese nombre no vale.'), findsOneWidget);
      await write(tester, 'Bien');
      await tap(tester, find.text('Crear'));
      expect(server.writes.last.body, containsPair('name', 'Bien'));
    });

    testWidgets('touching an icon does not move the others', (tester) async {
      await render(tester);
      await tap(tester, find.byTooltip('Nueva categoría'));
      await write(tester, 'Doctor');
      double x(String icon) =>
          tester.getTopLeft(find.byKey(ValueKey('icon-$icon'))).dx;
      final before = [x('stethoscope'), x('heart'), x('pill')];
      await tap(tester, find.byKey(const ValueKey('icon-pill')));
      expect([x('stethoscope'), x('heart'), x('pill')], before);
      expect(
        tester.widget<IconChoices>(find.byType(IconChoices)).selected,
        'pill',
      );
    });
  });

  group('one category', () {
    testWidgets('says how the month goes, on what, and its last movements', (
      tester,
    ) async {
      month.notesResponse = {
        'items': [
          for (var i = 0; i < 7; i++)
            {'note': 'Nota $i', 'amount': '${30000 - i * 1000}', 'count': 1},
        ],
        'unnamed': {'amount': '1000', 'count': 1},
        'rest': {'amount': '2000', 'count': 2},
        'total': {'amount': '234000', 'count': 12},
      };
      await render(tester);
      await tap(tester, find.text('Transporte'));
      expect(find.text('Categoría de gastos'), findsOneWidget);
      expect(find.text('En diciembre · 12 movimientos'), findsOneWidget);
      expect(find.text('L 310.00 más que al 28 de noviembre'), findsOneWidget);
      expect(
        month.requests.last,
        containsPair('to', isIn(['2026-11-28', '2026-12-28'])),
      );
      expect(month.noteRequests.single, {
        'from': '2026-12-01',
        'to': '2026-12-28',
        'kind': 'expense',
        'categoryId': 'car',
        'currency': 'HNL',
      });
      // Las cinco mayores; las demás, juntas.
      expect(find.text('Nota 4'), findsOneWidget);
      expect(find.text('Nota 5'), findsNothing);
      expect(find.text('L 510.00'), findsOneWidget);
      expect(movements.filters.single, {
        'limit': '5',
        'offset': '0',
        'includeCancelled': 'false',
        'categoryId': 'car',
      });
      await tester.scrollUntilVisible(
        find.text('Ver los 26 movimientos'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(tester, find.text('Ver los 26 movimientos'));
      expect(presets.single.categoryId, 'car');
      expect(presets.single.kind, 'expense');
      expect(presets.single.from, isNull);
      expect(changes, 0);
    });

    testWidgets('a quiet month says so instead of showing nothing', (
      tester,
    ) async {
      month.before.add(('home', 'Vivienda', '550000', 1, 'HNL', 'expense'));
      await render(tester);
      await tap(tester, find.text('Vivienda'));
      expect(
        find.text('En diciembre no has gastado nada aquí.'),
        findsOneWidget,
      );
      expect(
        find.text('L 5,500.00 menos que al 28 de noviembre'),
        findsOneWidget,
      );
      expect(month.noteRequests, isEmpty);
      await back(tester);
      await tap(tester, find.text('Comida'));
      expect(
        find.text('Nada al 28 de noviembre para comparar'),
        findsOneWidget,
      );
    });

    testWidgets('editing shows at once, without waiting for the list', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.text('Transporte'));
      await tap(tester, find.byTooltip('Editar categoría'));
      expect(find.textContaining('no se puede cambiar'), findsOneWidget);
      server.slowList = Completer();
      await write(tester, 'Carro');
      await tap(tester, find.text('Guardar'));
      expect(find.text('Categoría guardada.'), findsOneWidget);
      expect(find.text('Transporte'), findsNothing);
      await back(tester);
      expect(find.text('Carro'), findsOneWidget);
      expect(find.text('Transporte'), findsNothing);
      expect(changes, 1);
      server.slowList!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Carro'), findsOneWidget);
    });

    testWidgets('saving without changes writes nothing', (tester) async {
      await render(tester);
      await tap(tester, find.text('Transporte'));
      final reads = server.reads;
      await tap(tester, find.byTooltip('Editar categoría'));
      await tap(tester, find.text('Guardar'));
      expect(find.byType(CategoryForm), findsNothing);
      expect(server.writes, isEmpty);
      expect(server.reads, reads);
      expect(changes, 0);
    });

    testWidgets('an edit that fails can still be corrected', (tester) async {
      await render(tester);
      await tap(tester, find.text('Transporte'));
      await tap(tester, find.byTooltip('Editar categoría'));
      server.saveErrors.add(offline);
      await write(tester, 'Caro');
      await tap(tester, find.text('Guardar'));
      expect(find.textContaining('No pudimos confirmarlo'), findsOneWidget);
      await write(tester, 'Carro');
      await tap(tester, find.text('Guardar'));
      expect(server.writes.last.body, containsPair('name', 'Carro'));
      expect(find.text('Carro'), findsOneWidget);
    });

    testWidgets('archiving asks nothing and can be undone after leaving', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.text('Transporte'));
      server.slowList = Completer();
      await tap(tester, find.text('Archivar categoría'));
      expect(server.archives, 1);
      expect(find.text('Archivada'), findsOneWidget);
      expect(find.text('«Transporte» archivada.'), findsOneWidget);
      await back(tester);
      expect(find.text('Transporte'), findsNothing);
      expect(find.text('2 archivadas'), findsOneWidget);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(server.archives, 2);
      expect(find.text('Transporte'), findsOneWidget);
      expect(changes, 2);
      server.slowList!.complete();
      await tester.pumpAndSettle();
      // El aviso se va solo.
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.textContaining('restaurada'), findsNothing);
    });

    testWidgets('the notice to undo goes away by itself', (tester) async {
      await render(tester);
      await tap(tester, find.text('Transporte'));
      await tap(tester, find.text('Archivar categoría'));
      expect(find.text('Deshacer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.text('Deshacer'), findsNothing);
      expect(server.archives, 1);
    });

    testWidgets('a failed archive says so and keeps it', (tester) async {
      await render(tester);
      await tap(tester, find.text('Transporte'));
      server.archiveError = const ApiException('Sin conexión.', status: 503);
      await tap(tester, find.text('Archivar categoría'));
      expect(find.text('Sin conexión.'), findsOneWidget);
      expect(find.text('Archivada'), findsNothing);
      expect(changes, 1, reason: 'el servidor pudo archivarla');
    });

    testWidgets('cancelling a movement from here updates the month', (
      tester,
    ) async {
      await render(tester);
      await tap(tester, find.text('Transporte'));
      // La categoría es la de esta pantalla: no se repite en la fila.
      expect(find.textContaining('Comida'), findsNothing);
      month.now = [('car', 'Transporte', '230000', 11, 'HNL', 'expense')];
      await tap(tester, find.text('Almuerzo'));
      await tap(tester, find.text('Anular'));
      await tap(tester, find.text('Anular').last);
      expect(movements.cancellations, 1);
      expect(find.text('En diciembre · 11 movimientos'), findsOneWidget);
      expect(changes, 1);
      await back(tester);
      expect(find.text('L 2,300.00'), findsNWidgets(2));
    });

    testWidgets('what cannot be read is said, and the rest stays', (
      tester,
    ) async {
      await render(tester);
      month
        ..failMonth = true
        ..failNotes = true;
      await tap(tester, find.text('Transporte'));
      // Lo del mes ya se sabía por la lista.
      expect(find.text('En diciembre · 12 movimientos'), findsOneWidget);
      expect(find.textContaining('No pudimos cargar el detalle'), findsOne);
      expect(find.text('Últimos movimientos'), findsOneWidget);
    });
  });

  group('with large text on a small phone', () {
    /// Un nombre entero: ni puntos suspensivos ni fuera de la pantalla.
    void whole(WidgetTester tester, String text) {
      final paragraph = tester.renderObject<RenderBox>(find.text(text).first);
      final widget = tester.widget<Text>(find.text(text).first);
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(tester.element(find.text(text).first))
              .style
              .merge(widget.style),
        ),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(2),
        maxLines: widget.maxLines,
      )..layout(maxWidth: paragraph.size.width + .5);
      expect(painter.didExceedMaxLines, isFalse, reason: text);
      painter.dispose();
    }

    testWidgets('names are read whole, in the list and in the organizer', (
      tester,
    ) async {
      server.categoryRows.addAll([
        category('s', 'Suscripciones'),
        category('m', 'Supermercado y despensa'),
      ]);
      month.now.add(('s', 'Suscripciones', '63000', 3, 'HNL', 'expense'));
      await render(tester, width: 320, scale: 2);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Suscripciones'), 200);
      whole(tester, 'Suscripciones');
      await tester.scrollUntilVisible(
        find.text('Supermercado y despensa'),
        200,
      );
      whole(tester, 'Supermercado y despensa');
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('2 categorías sin icono propio'),
        -200,
      );
      await tap(tester, find.text('2 categorías sin icono propio'));
      await tester.scrollUntilVisible(find.text('Suscripciones'), 200);
      whole(tester, 'Suscripciones');
      expect(tester.takeException(), isNull);
    });

    /// Ninguna palabra empieza en un renglón y termina en otro.
    void unbroken(WidgetTester tester, String text) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text(text).hitTestable().first,
          matching: find.byType(RichText),
          matchRoot: true,
        ),
      );
      for (final word in RegExp(r'\S+').allMatches(text)) {
        final lines = {
          for (final box in paragraph.getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          ))
            box.top,
        };
        expect(lines, hasLength(1), reason: '«${word[0]}» en «$text»');
      }
    }

    testWidgets('one category and its form fit', (tester) async {
      month.notesResponse = {
        'items': [
          {'note': 'Gasolinera', 'amount': '150000', 'count': 3},
        ],
        'unnamed': {'amount': '84000', 'count': 9},
        'rest': {'amount': '0', 'count': 0},
        'total': {'amount': '234000', 'count': 12},
      };
      await render(tester, width: 320, scale: 2);
      unbroken(tester, 'Categorías');
      await tester.scrollUntilVisible(find.text('Transporte'), 200);
      await tap(tester, find.text('Transporte'));
      expect(tester.takeException(), isNull);
      unbroken(tester, 'Transporte');
      final page = find.byType(Scrollable).last;
      for (final name in ['Gasolinera', 'Sin detalle', 'Almuerzo']) {
        await tester.scrollUntilVisible(find.text(name), 120, scrollable: page);
        whole(tester, name);
        expect(tester.getSize(find.text(name)).width, greaterThan(100));
      }
      await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).last, const Offset(0, 4000));
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Editar categoría'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Más'));
      expect(tester.takeException(), isNull);
    });
  });
}
