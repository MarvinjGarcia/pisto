import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide fail;
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/catalogs/currencies.dart';
import 'package:money_manager/core/catalogs/timezones.dart';
import 'package:money_manager/core/widgets/tinted_dot.dart';
import 'package:money_manager/features/accounts/account_classifier.dart';
import 'package:money_manager/features/accounts/account_form.dart';
import 'package:money_manager/features/accounts/account_style.dart';
import 'package:money_manager/features/accounts/accounts_screen.dart';
import 'package:money_manager/features/categories/categories_screen.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_form.dart';
import 'package:money_manager/features/categories/category_icons.dart';
import 'package:money_manager/features/categories/category_organizer.dart';
import 'package:money_manager/features/categories/category_palette.dart';
import 'package:money_manager/features/categories/category_suggestions.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movement_filter_helpers.dart';
import 'catalog_test.dart' show CatalogFake, showForm, viewer, workspace;
import 'quick_add_test.dart' show ScriptedMovements;

Category category(
  String id,
  String name, {
  String kind = 'expense',
  String? icon = 'tag',
  String? color,
  bool archived = false,
}) => Category(
  id: id,
  name: name,
  kind: kind,
  color: color,
  icon: icon,
  archived: archived,
);

Account account(
  String id,
  String name, {
  String kind = 'other',
  String currency = 'HNL',
  int balance = 0,
  String? icon,
  String? color,
}) => Account(
  id: id,
  name: name,
  currency: currency,
  kind: kind,
  balance: BigInt.from(balance),
  included: true,
  archived: false,
  icon: icon,
  color: color,
);

/// Rechaza el guardado de algunas categorías o cuentas, para probar fallos parciales.
class FlakyFake extends CatalogFake {
  final failing = <String>{};
  @override
  Future<Category> saveCategory(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async {
    if (failing.contains(id)) {
      throw const ApiException('private detail', status: 503);
    }
    return super.saveCategory(workspaceId, data, id: id);
  }

  @override
  Future<Account> saveAccount(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async {
    if (failing.contains(id)) {
      throw const ApiException('private detail', status: 503);
    }
    return super.saveAccount(workspaceId, data, id: id);
  }
}

// Luminancia y contraste de WCAG 2.x.
double _luminance(Color c) {
  double channel(double v) =>
      v <= .03928 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  return .2126 * channel(c.r) + .7152 * channel(c.g) + .0722 * channel(c.b);
}

double contrast(Color a, Color b) {
  final hi = _luminance(a) > _luminance(b) ? a : b;
  final lo = identical(hi, a) ? b : a;
  return (_luminance(hi) + .05) / (_luminance(lo) + .05);
}

Color over(Color tint, Color surface) => Color.alphaBlend(tint, surface);

void main() {
  group('icon catalog', () {
    test('has 69 unique identifiers, each with label, group and glyph', () {
      expect(categoryIconCatalog, hasLength(69));
      expect(categoryIconIndex, hasLength(69));
      for (final entry in categoryIconCatalog) {
        expect(entry.id, matches(RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$')));
        expect(entry.label.trim(), isNotEmpty);
        expect(entry.group.trim(), isNotEmpty);
      }
      expect(categoryIconGroups.length, greaterThanOrEqualTo(8));
    });

    test('is exactly the allow-list the API enforces', () {
      final file = File('../api/src/categories/icon-catalog.ts');
      expect(file.existsSync(), isTrue, reason: 'falta ${file.path}');
      final api = {
        for (final m in RegExp(
          r"^\s*'([a-z0-9-]+)',\s*$",
          multiLine: true,
        ).allMatches(file.readAsStringSync()))
          m.group(1)!,
      };
      expect(categoryIconIndex.keys.toSet(), api);
    });

    test('unknown or missing identifiers fall back to the generic icon', () {
      expect(categoryIconFor(null).id, 'tag');
      expect(categoryIconFor('does-not-exist').id, 'tag');
      expect(categoryIconFor('fuel').label, 'Combustible');
    });

    test('searching ignores accents and capitals and matches synonyms', () {
      String first(String q) => searchCategoryIcons(q).first.id;
      expect(first('gasolina'), 'fuel');
      expect(first('FARMACIA'), 'pill');
      expect(first('cafe'), 'coffee');
      expect(first('comida rapida'), 'pizza');
      expect(searchCategoryIcons('zzzz'), isEmpty);
      expect(searchCategoryIcons('  '), hasLength(69));
    });
  });

  group('category suggestions', () {
    test('names map to a fitting icon', () {
      const expected = {
        'Alimentación': 'utensils',
        'Alimentos': 'utensils',
        'Comida': 'utensils',
        'Comida rápida': 'pizza',
        'Supermercado': 'apple',
        'Café con amigos': 'coffee',
        'Gasolina': 'fuel',
        'Combustible': 'fuel',
        'Gas': 'flame',
        'Taxi': 'car-taxi-front',
        'Bus': 'bus',
        'Transporte': 'car',
        'Alquiler': 'house',
        'Hogar': 'house',
        'Agua': 'droplets',
        'Luz': 'zap',
        'Internet': 'wifi',
        'Teléfono': 'smartphone',
        'Farmacia': 'pill',
        'Médico': 'stethoscope',
        'Salud': 'heart',
        'Gimnasio': 'dumbbell',
        'Ropa y calzado': 'shirt',
        'Educación': 'graduation-cap',
        'Mascota': 'paw-print',
        'Regalos': 'gift',
        'Cine': 'film',
        'Juegos': 'gamepad-2',
        'Vacaciones': 'tree-palm',
        'Impuestos': 'percent',
        'Seguro médico': 'stethoscope',
        'Seguro': 'shield-check',
        'Préstamo': 'landmark',
        'Otros': 'ellipsis',
      };
      for (final entry in expected.entries) {
        expect(
          suggestCategory(entry.key, kind: 'expense')?.icon,
          entry.value,
          reason: entry.key,
        );
      }
    });

    test(
      'income names use income-only rules and the expense rules stay out',
      () {
        expect(
          suggestCategory('Salario', kind: 'income')?.icon,
          'briefcase-business',
        );
        expect(suggestCategory('Freelance', kind: 'income')?.icon, 'handshake');
        expect(
          suggestCategory('Intereses', kind: 'income')?.icon,
          'trending-up',
        );
        expect(
          suggestCategory('Venta de cosas', kind: 'income')?.icon,
          'shopping-bag',
        );
        expect(suggestCategory('Aguinaldo', kind: 'income')?.icon, 'star');
        expect(suggestCategory('Alquiler', kind: 'income')?.icon, 'house');
        expect(
          suggestCategory('Otros ingresos', kind: 'income')?.icon,
          'banknote',
        );
        expect(suggestCategory('Salario', kind: 'expense'), isNull);
        expect(suggestCategory('Intereses', kind: 'expense'), isNull);
      },
    );

    test('whole-word rules do not fire inside longer words', () {
      // «gas» es el gas de cocina; «gasolina» no debe confundirse con él.
      expect(suggestCategory('Gasolina', kind: 'expense')?.icon, 'fuel');
      // «bar» exacto es un bar; «barbería» es peluquería.
      expect(suggestCategory('Bar', kind: 'expense')?.icon, 'beer');
      expect(suggestCategory('Barbería', kind: 'expense')?.icon, 'scissors');
    });

    test('unknown or empty names get no proposal', () {
      expect(suggestCategory('Xyzzy', kind: 'expense'), isNull);
      expect(suggestCategory('   ', kind: 'expense'), isNull);
    });

    test('every suggested icon and colour exists in the catalogs', () {
      final hex = categoryPalette.map((c) => c.hex).toSet();
      for (final name in [
        'Alimentación',
        'Gasolina',
        'Alquiler',
        'Salud',
        'Cine',
        'Ropa',
        'Seguro',
        'Mascota',
        'Educación',
        'Otros',
        'Agua',
        'Luz',
        'Regalos',
        'Café',
        'Bar',
        'Supermercado',
        'Taxi',
        'Vacaciones',
        'Internet',
      ]) {
        final s = suggestCategory(name, kind: 'expense')!;
        expect(categoryIconIndex, contains(s.icon), reason: name);
        expect(hex, contains(s.color), reason: name);
      }
    });

    test('only categories with the generic icon need presentation', () {
      expect(needsPresentation(category('a', 'A', icon: 'tag')), isTrue);
      expect(needsPresentation(category('a', 'A', icon: null)), isTrue);
      expect(
        needsPresentation(category('a', 'A', icon: 'removed-icon')),
        isTrue,
      );
      expect(needsPresentation(category('a', 'A', icon: 'fuel')), isFalse);
    });
  });

  group('colour palette', () {
    test(
      'has 17 distinct, valid, named colours with one dark red and no yellow',
      () {
        expect(categoryPalette, hasLength(17));
        expect(categoryPalette.map((c) => c.hex).toSet(), hasLength(17));
        expect(categoryPalette.map((c) => c.name).toSet(), hasLength(17));
        final reds = <String>[];
        for (final color in categoryPalette) {
          expect(color.hex, matches(RegExp(r'^#[0-9a-f]{6}$')));
          final c = categoryColor(color.hex);
          final hsl = HSLColor.fromColor(c);
          final hue = hsl.hue;
          if (hsl.saturation > .15 && (hue < 12 || hue > 350)) {
            reds.add(color.hex);
          }
          expect(
            hue > 48 && hue < 66 && hsl.saturation > .6 && hsl.lightness > .45,
            isFalse,
            reason: '${color.name} es amarillo',
          );
        }
        expect(reds, ['#b34747']);
        expect(paletteName('#D9622B'), 'Naranja');
        expect(paletteName('#123456'), '#123456');
        expect(paletteName(null), 'Sin color');
      },
    );

    test(
      'every colour keeps its icon readable on its own tint, light and dark',
      () {
        const light = [Color(0xFFFEF7FF), Color(0xFFFFFDF8), Color(0xFFFFFFFF)];
        const dark = [Color(0xFF141218), Color(0xFF1D1A15), Color(0xFF000000)];
        for (final color in categoryPalette) {
          final base = categoryColor(color.hex);
          for (final (surfaces, brightness) in [
            (light, Brightness.light),
            (dark, Brightness.dark),
          ]) {
            final glyph = TintedDot.glyph(base, brightness);
            for (final surface in surfaces) {
              final ratio = contrast(
                glyph,
                over(TintedDot.tint(base), surface),
              );
              expect(
                ratio,
                greaterThanOrEqualTo(3),
                reason:
                    '${color.name} $brightness ${ratio.toStringAsFixed(2)}:1',
              );
            }
          }
          // La marca de selección blanca también debe verse sobre el color.
          expect(
            contrast(Colors.white, base),
            greaterThanOrEqualTo(3),
            reason: 'check sobre ${color.name}',
          );
        }
      },
    );
  });

  group('account kinds', () {
    test('names suggest a kind', () {
      const expected = {
        'Efectivo': 'cash',
        'Caja chica': 'cash',
        'Billetera': 'cash',
        'Banco Atlántida': 'bank',
        'Ficohsa ahorro': 'bank',
        'BAC': 'bank',
        'Ahorros USD': 'bank',
        'Mi cuenta': 'bank',
        'Cooperativa Elga': 'cooperative',
        'Coope ahorro': 'cooperative',
        'Tarjeta Visa': 'credit',
        'Visa Banco X': 'credit',
        'Mastercard': 'credit',
      };
      for (final entry in expected.entries) {
        expect(suggestAccountKind(entry.key), entry.value, reason: entry.key);
      }
      expect(suggestAccountKind('Zzz'), isNull);
      expect(suggestAccountKind(''), isNull);
    });

    test(
      'every kind the API accepts has a style, and unknown kinds fall back',
      () {
        expect(accountKindStyles.keys, [
          'cash',
          'bank',
          'cooperative',
          'credit',
          'other',
        ]);
        expect(accountKindStyle('bank').label, 'Cuenta bancaria');
        expect(accountKindStyle('cooperative').label, 'Cooperativa');
        expect(accountKindStyle('weird').label, 'Otra');
        expect(accountKindStyle(null).label, 'Otra');
      },
    );
  });

  group('currency and timezone catalogs', () {
    test('currencies are unique ISO-style codes with a Spanish name', () {
      expect(
        currencyCatalog.map((c) => c.code).toSet(),
        hasLength(currencyCatalog.length),
      );
      for (final currency in currencyCatalog) {
        expect(currency.code, matches(RegExp(r'^[A-Z]{3}$')));
        expect(currency.name.trim(), isNotEmpty);
      }
      expect(currencyCatalog.first.code, 'HNL');
      expect(currencyName('USD'), 'Dólar estadounidense');
      expect(currencyName('XXX'), 'XXX');
    });

    test('timezones are unique IANA identifiers with a place', () {
      expect(
        timezoneCatalog.map((z) => z.id).toSet(),
        hasLength(timezoneCatalog.length),
      );
      for (final zone in timezoneCatalog) {
        expect(zone.id, matches(RegExp(r'^([A-Za-z_]+/)+[A-Za-z_\-]+$|^UTC$')));
        expect(zone.place.trim(), isNotEmpty);
      }
      expect(timezoneCatalog.first.id, 'America/Tegucigalpa');
      expect(timezoneCatalog.first.city, 'Tegucigalpa');
      expect(timezonePlace('America/Argentina/Buenos_Aires'), 'Argentina');
      expect(timezonePlace('Mars/Olympus'), 'Mars/Olympus');
    });
  });

  group('category form', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('choosing an icon by hand stops the name from overriding it', (
      tester,
    ) async {
      tall(tester);
      final repository = CatalogFake();
      await showForm(
        tester,
        CategoryForm(workspace: workspace, repository: repository),
      );
      await tester.tap(find.text('General'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Café'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Gasolina');
      await tester.pump();
      expect(find.text('Combustible'), findsNothing);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.writes.single.body['icon'], 'coffee');
    });

    testWidgets('the icon picker filters by synonym and groups the rest', (
      tester,
    ) async {
      tall(tester);
      await showForm(
        tester,
        CategoryForm(workspace: workspace, repository: CatalogFake()),
      );
      await tester.tap(find.text('General'));
      await tester.pumpAndSettle();
      expect(find.text('Comida y bebida'), findsOneWidget);
      expect(find.text('Cine'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'medicina');
      await tester.pumpAndSettle();
      expect(find.text('Farmacia'), findsOneWidget);
      expect(find.text('Cine'), findsNothing);
      expect(find.text('Comida y bebida'), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'zzzzz');
      await tester.pumpAndSettle();
      expect(find.textContaining('No hay iconos'), findsOneWidget);
    });

    testWidgets(
      'a colour is chosen from named swatches, with its name announced',
      (tester) async {
        tall(tester);
        final semantics = tester.ensureSemantics();
        final repository = CatalogFake();
        await showForm(
          tester,
          CategoryForm(workspace: workspace, repository: repository),
        );
        await tester.enterText(find.byType(TextFormField).first, 'Algo');
        await tester.tap(find.bySemanticsLabel('Color Rosa'));
        await tester.pump();
        expect(find.text('Color · Rosa'), findsOneWidget);
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(repository.writes.single.body['color'], '#c2456b');
        semantics.dispose();
      },
    );

    testWidgets(
      'a colour outside the palette is kept and offered as the current one',
      (tester) async {
        tall(tester);
        final semantics = tester.ensureSemantics();
        final repository = CatalogFake();
        final imported = category(
          'i',
          'Importada',
          icon: 'fuel',
          color: '#123456',
        );
        repository.categoryRows.add(imported);
        await showForm(
          tester,
          CategoryForm(
            workspace: workspace,
            repository: repository,
            category: imported,
          ),
        );
        expect(find.bySemanticsLabel('Color Actual'), findsOneWidget);
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(repository.writes.single.body['color'], '#123456');
        semantics.dispose();
      },
    );

    testWidgets('switching to income re-suggests unless something was chosen', (
      tester,
    ) async {
      tall(tester);
      await showForm(
        tester,
        CategoryForm(workspace: workspace, repository: CatalogFake()),
      );
      await tester.enterText(find.byType(TextFormField).first, 'Salario');
      await tester.pump();
      // Como gasto «Salario» no se reconoce.
      expect(find.text('General'), findsOneWidget);
      await tester.tap(find.text('Ingreso'));
      await tester.pump();
      expect(find.text('Trabajo'), findsOneWidget);
    });
  });

  group('categories screen', () {
    Future<void> render(
      WidgetTester tester,
      CatalogFake repository, {
      Workspace space = workspace,
    }) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CategoriesScreen(repository: repository, workspace: space),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'no categories shows a guided empty state that opens the form',
      (tester) async {
        await render(tester, CatalogFake());
        expect(find.text('Aún no tienes categorías'), findsOneWidget);
        await tester.tap(find.text('Crear mi primera categoría'));
        await tester.pumpAndSettle();
        expect(find.byType(CategoryForm), findsOneWidget);
      },
    );

    testWidgets('a viewer sees the explanation but no way to create', (
      tester,
    ) async {
      await render(tester, CatalogFake(), space: viewer);
      expect(find.text('Aún no tienes categorías'), findsOneWidget);
      expect(find.text('Crear mi primera categoría'), findsNothing);
    });

    testWidgets(
      'the organizer banner counts categories with the generic icon',
      (tester) async {
        final repository = CatalogFake()
          ..categoryRows.addAll([
            category('a', 'Gasolina'),
            category('b', 'Cine', icon: null),
            category('c', 'Salud', icon: 'heart'),
            category('d', 'Vieja', archived: true),
          ]);
        await render(tester, repository);
        expect(find.text('2 categorías sin icono propio'), findsOneWidget);
        await render(tester, repository, space: viewer);
        expect(find.textContaining('sin icono propio'), findsNothing);
      },
    );

    testWidgets('no banner once every category has its own icon', (
      tester,
    ) async {
      final repository = CatalogFake()
        ..categoryRows.add(category('c', 'Salud', icon: 'heart'));
      await render(tester, repository);
      expect(find.textContaining('sin icono propio'), findsNothing);
    });

    testWidgets('searching appears with many categories and narrows the list', (
      tester,
    ) async {
      final repository = CatalogFake()
        ..categoryRows.addAll([
          for (var i = 0; i < 12; i++)
            category(
              'c$i',
              i == 7 ? 'Veterinario' : 'Categoría $i',
              icon: 'heart',
            ),
        ]);
      await render(tester, repository);
      expect(find.text('12 categorías'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar categoría'),
        'veter',
      );
      await tester.pump();
      expect(find.text('Veterinario'), findsOneWidget);
      expect(find.text('Categoría 3'), findsNothing);
      expect(find.text('1 categoría'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar categoría'),
        'nada',
      );
      await tester.pump();
      expect(find.text('No hay categorías en este filtro'), findsOneWidget);
    });

    testWidgets('tapping a row edits it; the menu is the only other action', (
      tester,
    ) async {
      final repository = CatalogFake()
        ..categoryRows.add(category('a', 'Comida', icon: 'utensils'));
      await render(tester, repository);
      await tester.tap(find.text('Comida'));
      await tester.pumpAndSettle();
      expect(find.byType(CategoryForm), findsOneWidget);
    });
  });

  group('category organizer', () {
    late FlakyFake repository;
    int? result;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      result = null;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    result = await Navigator.of(context).push<int>(
                      MaterialPageRoute(
                        builder: (_) => CategoryOrganizerScreen(
                          workspace: workspace,
                          repository: repository,
                        ),
                      ),
                    ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
    }

    setUp(() {
      repository = FlakyFake()
        ..categoryRows.addAll([
          category('fuel', 'Gasolina'),
          category('pay', 'Salario', kind: 'income'),
          category('odd', 'Xyzzy'),
          category('home', 'Hogar', icon: 'house', color: '#8a6a1f'),
          category('old', 'Cine', archived: true),
        ]);
    });

    testWidgets(
      'splits categories into proposed and unknown, leaving styled and archived ones out',
      (tester) async {
        await open(tester);
        expect(find.text('Con propuesta (2)'), findsOneWidget);
        expect(find.text('Sin propuesta (1)'), findsOneWidget);
        expect(find.text('Hogar'), findsNothing);
        expect(find.text('Cine'), findsNothing);
        expect(find.text('Aplicar 2 cambios'), findsOneWidget);
        expect(repository.writes, isEmpty, reason: 'nada se guarda al abrir');
      },
    );

    testWidgets(
      'applying saves only name, colour and icon of the chosen ones, then closes',
      (tester) async {
        await open(tester);
        await tester.tap(find.text('Aplicar 2 cambios'));
        await tester.pumpAndSettle();
        expect(repository.writes, hasLength(2));
        final byId = {for (final w in repository.writes) w.id: w.body};
        expect(byId['fuel'], {
          'name': 'Gasolina',
          'color': '#2f6fb3',
          'icon': 'fuel',
        });
        expect(byId['pay'], {
          'name': 'Salario',
          'color': '#1d7a50',
          'icon': 'briefcase-business',
        });
        expect(byId.containsKey('odd'), isFalse);
        expect(result, 2);
        expect(find.byType(CategoryOrganizerScreen), findsNothing);
      },
    );

    testWidgets('unchecking a proposal leaves that category untouched', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(find.text('Aplicar 1 cambio'), findsOneWidget);
      await tester.tap(find.text('Aplicar 1 cambio'));
      await tester.pumpAndSettle();
      expect(repository.writes, hasLength(1));
    });

    testWidgets(
      'an unknown name stays as it is until an icon is chosen by hand',
      (tester) async {
        await open(tester);
        final unknown = tester.widget<Checkbox>(find.byType(Checkbox).last);
        expect(unknown.onChanged, isNull);
        await tester.tap(find.text('Xyzzy'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Listo'));
        await tester.pumpAndSettle();
        expect(find.text('Aplicar 2 cambios'), findsOneWidget);
        await tester.tap(find.text('Xyzzy'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('General'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Música'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Listo'));
        await tester.pumpAndSettle();
        expect(find.text('Aplicar 3 cambios'), findsOneWidget);
        await tester.tap(find.text('Aplicar 3 cambios'));
        await tester.pumpAndSettle();
        final odd = repository.writes.singleWhere((w) => w.id == 'odd').body;
        expect(odd['icon'], 'music');
        expect(result, 3);
      },
    );

    testWidgets(
      'a failure keeps the screen open, hides internals and can be retried',
      (tester) async {
        repository.failing.add('fuel');
        await open(tester);
        await tester.tap(find.text('Aplicar 2 cambios'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('1 categoría no se pudo actualizar'),
          findsOneWidget,
        );
        expect(find.textContaining('private detail'), findsNothing);
        expect(find.text('Gasolina'), findsOneWidget);
        expect(
          find.text('Salario'),
          findsNothing,
          reason: 'la guardada sale de la lista',
        );
        expect(find.textContaining('No se pudo guardar'), findsOneWidget);
        expect(find.byType(CategoryOrganizerScreen), findsOneWidget);
        repository.failing.clear();
        await tester.tap(find.text('Aplicar 1 cambio'));
        await tester.pumpAndSettle();
        expect(find.byType(CategoryOrganizerScreen), findsNothing);
        expect(result, 2);
      },
    );

    testWidgets('when everything is already styled it says so', (tester) async {
      repository.categoryRows.removeWhere((c) => c.icon == 'tag');
      await open(tester);
      expect(find.textContaining('ya tienen icono'), findsOneWidget);
    });

    testWidgets('"Ahora no" closes without saving anything', (tester) async {
      await open(tester);
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(repository.writes, isEmpty);
      expect(result, 0);
    });
  });

  group('accounts', () {
    late FlakyFake repository;
    Future<void> render(
      WidgetTester tester, {
      Workspace space = workspace,
    }) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountsScreen(repository: repository, workspace: space),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      repository = FlakyFake()
        ..accountRows.addAll([
          account('cash', 'Efectivo', balance: 150000),
          account('bank', 'Banco Atlántida', balance: -2500),
          account('card', 'Tarjeta Visa'),
          account('odd', 'Zzz', currency: 'USD'),
          account('ok', 'Ahorro', kind: 'bank'),
        ]);
    });

    testWidgets('lists accounts with their type, currency and signed balance', (
      tester,
    ) async {
      await render(tester);
      expect(find.text('L 1,500.00'), findsOneWidget);
      expect(find.text('−L 25.00'), findsOneWidget);
      await tester.tap(find.text('Zzz'));
      await tester.pumpAndSettle();
      expect(find.text('USD'), findsWidgets);
      expect(find.text('Otra'), findsWidgets);
      await tester.tap(find.byTooltip('Cuenta siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('Ahorro'), findsOneWidget);
      expect(find.text('Cuenta bancaria'), findsWidgets);
    });

    testWidgets(
      'the banner counts unclassified accounts and opens the classifier',
      (tester) async {
        await render(tester);
        expect(find.text('4 cuentas sin tipo'), findsOneWidget);
        await tester.tap(find.text('4 cuentas sin tipo'));
        await tester.pumpAndSettle();
        expect(find.byType(AccountClassifierScreen), findsOneWidget);
        expect(find.text('Aplicar 3 cambios'), findsOneWidget);
      },
    );

    testWidgets('a viewer is not offered the classifier', (tester) async {
      await render(tester, space: viewer);
      expect(find.textContaining('sin tipo'), findsNothing);
    });

    testWidgets(
      'classifying changes only the kind and keeps name and total inclusion',
      (tester) async {
        await render(tester);
        await tester.tap(find.text('4 cuentas sin tipo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Aplicar 3 cambios'));
        await tester.pumpAndSettle();
        expect(repository.writes, hasLength(3));
        final byId = {for (final w in repository.writes) w.id: w.body};
        expect(byId['cash'], {
          'name': 'Efectivo',
          'kind': 'cash',
          'includeInTotal': true,
        });
        expect(byId['bank']!['kind'], 'bank');
        expect(byId['card']!['kind'], 'credit');
        expect(byId.containsKey('odd'), isFalse);
        // Los saldos no se tocan: solo viajan nombre, tipo e inclusión.
        expect(
          repository.accountRows.firstWhere((a) => a.id == 'cash').balance,
          BigInt.from(150000),
        );
        expect(find.text('Se actualizaron 3 cuentas.'), findsOneWidget);
        expect(find.text('1 cuenta sin tipo'), findsOneWidget);
      },
    );

    testWidgets('the proposal can be changed or declined per account', (
      tester,
    ) async {
      await render(tester);
      await tester.tap(find.text('4 cuentas sin tipo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Otra').first);
      await tester.pump();
      expect(find.text('Aplicar 2 cambios'), findsOneWidget);
      // La cuenta sin propuesta se clasifica a mano.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Efectivo').last);
      await tester.pump();
      expect(find.text('Aplicar 3 cambios'), findsOneWidget);
    });

    testWidgets(
      'failures stay on screen with a generic message and can be retried',
      (tester) async {
        repository.failing.add('cash');
        await render(tester);
        await tester.tap(find.text('4 cuentas sin tipo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Aplicar 3 cambios'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('1 cuenta no se pudo actualizar'),
          findsOneWidget,
        );
        expect(find.textContaining('private detail'), findsNothing);
        repository.failing.clear();
        await tester.tap(find.text('Aplicar 1 cambio'));
        await tester.pumpAndSettle();
        expect(find.byType(AccountClassifierScreen), findsNothing);
      },
    );

    testWidgets('no accounts shows a guided empty state that opens the form', (
      tester,
    ) async {
      repository.accountRows.clear();
      await render(tester);
      expect(find.text('Crea tu primera cuenta'), findsOneWidget);
      await tester.tap(find.text('Crear mi primera cuenta'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountForm), findsOneWidget);
    });

    testWidgets(
      'a new account takes its kind from the name until one is chosen',
      (tester) async {
        await showForm(
          tester,
          AccountForm(workspace: workspace, repository: repository),
        );
        await tester.enterText(
          find.byType(TextFormField).first,
          'Tarjeta Mastercard',
        );
        await tester.pump();
        expect(
          tester
              .widget<ChoiceChip>(
                find.widgetWithText(ChoiceChip, 'Tarjeta de crédito'),
              )
              .selected,
          isTrue,
        );
        await tester.tap(find.widgetWithText(ChoiceChip, 'Efectivo'));
        await tester.pump();
        await tester.enterText(
          find.byType(TextFormField).first,
          'Banco Ficohsa',
        );
        await tester.pump();
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Efectivo'))
              .selected,
          isTrue,
          reason: 'lo elegido a mano no se pisa',
        );
      },
    );

    testWidgets('the currency is picked from a searchable list', (
      tester,
    ) async {
      await showForm(
        tester,
        AccountForm(workspace: workspace, repository: repository),
      );
      await tester.ensureVisible(find.textContaining('Lempira'));
      await tester.tap(find.textContaining('Lempira'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'quetzal');
      await tester.pumpAndSettle();
      await tester.tap(find.text('GTQ · Quetzal guatemalteco'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Cuenta Guatemala',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.writes.single.body['currency'], 'GTQ');
    });

    testWidgets('type, icon and colour are saved independently', (
      tester,
    ) async {
      await showForm(
        tester,
        AccountForm(workspace: workspace, repository: repository),
      );
      await tester.enterText(
        find.byType(TextFormField).first,
        'Cooperativa principal',
      );
      await tester.pump();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Cooperativa'))
            .selected,
        isTrue,
      );
      await tester.tap(find.text('Diseño'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Familia'));
      await tester.tap(find.text('Familia'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'ahorro');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahorro'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.bySemanticsLabel('Color Ciruela'));
      await tester.tap(find.bySemanticsLabel('Color Ciruela'));
      await tester.pump();
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(
        repository.writes.single.body,
        containsPair('kind', 'cooperative'),
      );
      expect(repository.writes.single.body, containsPair('icon', 'piggy-bank'));
      expect(repository.writes.single.body, containsPair('color', '#8e2f5a'));
    });
  });

  group('movements empty states', () {
    Future<void> render(WidgetTester tester, Workspace space) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MovementsScreen(
              workspace: space,
              finance: CatalogFake(),
              repository: ScriptedMovements(const []),
              showCreateButton: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'a space with no movements explains how to record the first one',
      (tester) async {
        await render(tester, workspace);
        expect(find.text('Aún no hay movimientos'), findsOneWidget);
        expect(find.textContaining('botón «+»'), findsOneWidget);
        expect(find.text('Quitar filtros'), findsNothing);
      },
    );

    testWidgets('a viewer is told movements will appear, not how to add them', (
      tester,
    ) async {
      await render(tester, viewer);
      expect(find.text('Aún no hay movimientos'), findsOneWidget);
      expect(find.textContaining('botón «+»'), findsNothing);
    });

    testWidgets('with a filter on, the empty state offers to clear it', (
      tester,
    ) async {
      await render(tester, workspace);
      await chooseKind(tester, 'expense');
      await tester.pumpAndSettle();
      expect(
        find.text('No hay movimientos para estos filtros.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Quitar filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Aún no hay movimientos'), findsOneWidget);
    });
  });

  testWidgets('the wallet opens its editor as a bottom sheet', (tester) async {
    final repository = CatalogFake()..accountRows.add(account('a', 'Efectivo'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountsScreen(repository: repository, workspace: workspace),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Editar cuenta'), 200);
    await tester.tap(find.text('Editar cuenta'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byTooltip('Cerrar editor'), findsOneWidget);
  });
}
