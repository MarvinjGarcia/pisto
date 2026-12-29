import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/accounts/account_style.dart'
    show cardPalette;
import 'package:money_manager/features/categories/category.dart'
    show categoryColor;
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/space_form.dart';
import 'package:money_manager/features/workspaces/space_style.dart';
import 'package:money_manager/features/workspaces/spaces_sheet.dart';
import 'package:money_manager/features/workspaces/workspace_repository.dart';
import 'package:money_manager/features/workspaces/workspace_selection.dart';

// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'more_screen_test.dart' show loadFonts;
import 'movements_test.dart' show FakeMovements;
import 'widget_test.dart' show FakeAuth, FakeFinance;

import 'package:money_manager/core/motion/space_deck.dart';
import 'package:money_manager/core/motion/page_transitions.dart';
import 'package:money_manager/features/movements/movement_flow.dart';

class Spaces extends FakeFinance implements WorkspaceRepository {
  final values = <Workspace>[
    const Workspace(
      id: 'one',
      name: 'Personal',
      currency: 'HNL',
      role: 'owner',
    ),
    const Workspace(
      id: 'two',
      name: 'Compartido',
      currency: 'USD',
      role: 'viewer',
    ),
  ];
  final attempts = <String>[];
  final updates = <(String, String, String)>[];
  bool createFails = false;

  /// Lo que responde el servidor al guardar, si no es que sí.
  Object? createError, updateError;

  /// El espacio se crea, pero la respuesta no llega.
  bool answerLost = false;

  /// Cuántas veces se pidió la lista, y una respuesta que tarda.
  int reads = 0;
  Completer<List<Workspace>>? slowList;
  @override
  Future<List<Workspace>> workspaces() async {
    reads++;
    return slowList == null ? List.of(values) : await slowList!.future;
  }

  @override
  Future<Workspace> create(
    String operation,
    String name,
    String currency,
    bool defaults,
  ) async {
    attempts.add(operation);
    if (createFails) throw const ApiException('Intenta nuevamente.');
    if (createError != null) throw createError!;
    final space = Workspace(
      id: 'new',
      name: name,
      currency: currency,
      role: 'owner',
    );
    values.add(space);
    if (answerLost) throw const ApiException('Sin respuesta.');
    return space;
  }

  @override
  Future<void> update(String id, String name, String currency) async {
    updates.add((id, name, currency));
    if (updateError != null) throw updateError!;
    final index = values.indexWhere((s) => s.id == id);
    values[index] = Workspace(
      id: id,
      name: name,
      currency: currency,
      role: values[index].role,
    );
  }
}

Future<void> press(WidgetTester tester, String text) async {
  final finder = find.text(text);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      180,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.ensureVisible(finder.last);
  await tester.pumpAndSettle();
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

Future<void> openWorkspacePicker(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Mi cuenta'));
  await tester.pumpAndSettle();
  await press(tester, 'Cambiar espacio');
}

void main() {
  test('selection is scoped by user', () async {
    final store = MemoryWorkspaceSelection();
    await store.save('alice', 'one');
    await store.save('bob', 'two');
    expect(await store.read('alice'), 'one');
    expect(await store.read('bob'), 'two');
    expect(await store.read('unknown'), isNull);
  });
  test('API sends creation receipt and editable metadata only', () async {
    final requests = <http.Request>[];
    final repo = ApiWorkspaceRepository(
      ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: FakeAuth('user'),
        transport: MockClient((request) async {
          requests.add(request);
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          return http.Response(
            jsonEncode({
              'id': 'new',
              'name': 'Viaje',
              'base_currency': 'HNL',
              'role': 'owner',
            }),
            200,
          );
        }),
      ),
    );
    await repo.create('op', 'Viaje', 'HNL', true);
    await repo.update('new', 'Viaje', 'USD');
    expect(jsonDecode(requests[0].body), {
      'operationId': 'op',
      'name': 'Viaje',
      'baseCurrency': 'HNL',
      'defaultCategories': true,
    });
    expect(requests[1].method, 'PATCH');
    expect(jsonDecode(requests[1].body), {
      'name': 'Viaje',
      'baseCurrency': 'USD',
    });
  });

  test(
    'a space is dressed after its name, and each in its own colour',
    () async {
      expect(suggestSpaceIcon('Casa y familia'), 'house');
      expect(suggestSpaceIcon('Viaje a Roatán'), 'plane');
      expect(suggestSpaceIcon('Mi negocio'), 'briefcase-business');
      expect(suggestSpaceIcon('Compartido'), 'users');
      expect(suggestSpaceIcon('Personal'), 'wallet');
      // «Casa» dentro de otra palabra no cuenta.
      expect(suggestSpaceIcon('Ocasa'), isNull);
      expect(suggestSpaceIcon(''), isNull);

      final store = MemoryUsageStore();
      final styles = SpaceStyles(store);
      addTearDown(styles.dispose);
      final spaces = [
        for (var i = 0; i < 8; i++)
          Workspace(id: '$i', name: 'E$i', currency: 'HNL', role: 'owner'),
      ];
      await styles.load(spaces);
      expect(
        {for (final s in spaces) styles.look(s.id, s.name).color}.length,
        8,
      );
      // El de uno nuevo es el siguiente, y no cambia al crearse.
      final next = styles.defaultColor(null);
      await styles.load([
        ...spaces,
        const Workspace(id: 'x', name: 'X', currency: 'HNL', role: 'owner'),
      ]);
      expect(styles.look('x', 'X').color, next);
    },
  );

  test(
    'the look of a space survives restarts, also if the store fails',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      for (final store in [MemoryUsageStore(), PrefsUsageStore()]) {
        expect(await store.spaceStyle('one'), (icon: null, color: null));
        await store.saveSpaceStyle('one', (icon: null, color: '#2e7d4f'));
        expect(await store.spaceStyle('one'), (icon: null, color: '#2e7d4f'));
        await store.saveSpaceStyle('one', (icon: 'plane', color: null));
        expect(await store.spaceStyle('one'), (icon: 'plane', color: null));
        expect(await store.spaceStyle('two'), (icon: null, color: null));
      }
      expect((await PrefsUsageStore().spaceStyle('one')).icon, 'plane');
      SharedPreferencesAsyncPlatform.instance = null;
      final broken = PrefsUsageStore();
      await broken.saveSpaceStyle('one', (icon: 'plane', color: null));
      expect(await broken.spaceStyle('one'), (icon: null, color: null));
    },
  );

  test('categories left without an icon are remembered by space', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    for (final store in [MemoryUsageStore(), PrefsUsageStore()]) {
      expect(await store.plainCategories('one'), isEmpty);
      await store.addPlainCategories('one', ['a', 'b']);
      await store.addPlainCategories('one', ['b', 'c']);
      expect(await store.plainCategories('one'), {'a', 'b', 'c'});
      expect(await store.plainCategories('two'), isEmpty);
    }
    expect(await PrefsUsageStore().plainCategories('one'), {'a', 'b', 'c'});
    SharedPreferencesAsyncPlatform.instance = null;
    final broken = PrefsUsageStore();
    await broken.addPlainCategories('one', ['a']);
    expect(await broken.plainCategories('one'), isEmpty);
  });

  group('in the app', () {
    // Con la letra de verdad: la de pruebas es mucho más ancha.
    setUpAll(loadFonts);
    late Spaces repo;
    late MemoryUsageStore usage;
    late MemoryWorkspaceSelection store;
    late FakeAuth auth;
    late SessionController session;
    late ThemeController theme;

    setUp(() {
      repo = Spaces();
      usage = MemoryUsageStore();
      store = MemoryWorkspaceSelection();
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
    });
    tearDown(() async {
      session.dispose();
      theme.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    });

    Future<void> render(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MoneyManagerApp(
          key: UniqueKey(),
          session: session,
          repository: repo,
          workspaces: repo,
          movements: FakeMovements(),
          workspaceSelection: store,
          usage: usage,
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
    }

    final label = find.byKey(const ValueKey('active-workspace-label'));
    Finder tab(String name) => find.descendant(
      of: find.byType(PistoNavBar),
      matching: find.byTooltip(name),
    );
    Finder inSheet(String text) => find.descendant(
      of: find.byType(SpacesSheet),
      matching: find.text(text),
    );
    Finder inForm(Finder finder) =>
        find.descendant(of: find.byType(SpaceForm), matching: finder);

    /// Toca el nombre del espacio, arriba.
    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(find.text('Tus espacios'), findsOneWidget);
    }

    Future<void> edit(WidgetTester tester, String name) async {
      await openSheet(tester);
      await tester.tap(find.byTooltip('Editar $name'));
      await tester.pumpAndSettle();
      expect(find.text('Editar espacio'), findsOneWidget);
    }

    Future<void> create(WidgetTester tester, String name) async {
      await openSheet(tester);
      await press(tester, 'Nuevo espacio');
      await tester.enterText(inForm(find.byType(TextField)), name);
      await tester.pumpAndSettle();
    }

    bool dealing(WidgetTester tester) =>
        tester.state<SpaceDeckStageState>(find.byType(SpaceDeckStage)).dealing;
    String active(WidgetTester tester) => tester
        .widget<HomeScreen>(find.byType(HomeScreen, skipOffstage: false))
        .workspace
        .id;
    String typed(WidgetTester tester) => tester
        .widget<TextField>(inForm(find.byType(TextField)))
        .controller!
        .text;
    bool enabled(WidgetTester tester) =>
        tester.widget<TextField>(inForm(find.byType(TextField))).enabled!;
    Color tileColor(WidgetTester tester, Finder within) =>
        (tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.descendant(
                              of: within,
                              matching: find.byType(SpaceTile),
                            ),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration!
                as BoxDecoration)
            .color!;

    for (final brightness in Brightness.values) {
      for (final width in [320.0, 390.0]) {
        testWidgets(
          'the sheet and both forms fit at 200% on ${width.toInt()} px in ${brightness.name}',
          (tester) async {
            repo.values[0] = const Workspace(
              id: 'one',
              name: 'Personal y gastos compartidos de la casa',
              currency: 'HNL',
              role: 'admin',
            );
            await theme.setMode(
              brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
            );
            await render(tester, size: Size(width, 800), scale: 2);
            await openSheet(tester);
            expect(tester.takeException(), isNull);
            await tester.tap(
              find.byTooltip('Editar Personal y gastos compartidos de la casa'),
            );
            await tester.pumpAndSettle();
            await press(tester, 'USD');
            expect(tester.takeException(), isNull);
            await press(tester, 'Cancelar');
            await press(tester, 'Descartar');
            await press(tester, 'Nuevo espacio');
            await tester.ensureVisible(find.text('Crear'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets(
      'the selection is remembered and a new space opens in the wallet',
      (tester) async {
        await store.save('user', 'two');
        await render(tester);
        expect(active(tester), 'two');
        await openWorkspacePicker(tester);
        await press(tester, 'Personal');
        expect(active(tester), 'one');
        expect(await store.read('user'), 'one');
        await tester.tap(tab('Movimientos'));
        await tester.pumpAndSettle();
        await create(tester, 'Viaje');
        await press(tester, 'Crear');
        // Se cierran las dos hojas y se ve su billetera, para poner la primera cuenta.
        expect(find.byType(SpacesSheet), findsNothing);
        expect(find.byType(SpaceForm), findsNothing);
        expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
        expect(find.text('Ahora estás en Viaje'), findsOneWidget);
        expect(active(tester), 'new');
        expect(await store.read('user'), 'new');
      },
    );

    testWidgets('each row says what matters and tapping it uses that space', (
      tester,
    ) async {
      await render(tester);
      await openSheet(tester);
      // «Propietario» no aporta nada; lo demás, sí.
      expect(inSheet('HNL · En uso'), findsOneWidget);
      expect(inSheet('USD · Solo lectura'), findsOneWidget);
      await tester.tap(inSheet('Compartido'));
      await tester.pumpAndSettle();
      expect(find.byType(SpacesSheet), findsNothing);
      expect(active(tester), 'two');
      // Tocar el que ya se usa solo cierra la hoja.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await openSheet(tester);
      await tester.tap(inSheet('Compartido'));
      await tester.pumpAndSettle();
      expect(find.byType(SpacesSheet), findsNothing);
      expect(find.textContaining('Ahora estás en'), findsNothing);
    });

    testWidgets('changing space keeps the tab you were in and says so', (
      tester,
    ) async {
      await render(tester);
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      // Vale tocar el título, no solo el nombre pequeño.
      await tester.tap(find.text('Movimientos').first);
      await tester.pumpAndSettle();
      await tester.tap(inSheet('Compartido'));
      await tester.pump();
      // La baraja lo cuenta: mientras la pantalla cae al mazo sigue siendo la
      // de antes, y se cambia por debajo cuando ya no se ve.
      await tester.pump(SpaceDeck.landsAfter ~/ 2);
      expect(dealing(tester), isTrue);
      expect(tester.widget<Text>(label).data, 'Personal', reason: 'aún no');
      await tester.pump(SpaceDeck.landsAfter);
      await tester.pump();
      expect(tester.widget<Text>(label).data, 'Compartido');
      expect(
        find.bySemanticsLabel('Ahora estás en Compartido'),
        findsNothing,
        reason: 'la carta aún va hacia el centro',
      );
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(
        find.bySemanticsLabel('Ahora estás en Compartido'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(dealing(tester), isFalse);
      // Ya lo dijo la baraja: abajo no queda ningún aviso.
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.widget<Text>(label).data, 'Compartido');
      expect(find.byType(HomeScreen).hitTestable(), findsNothing);
      expect(find.text('Movimientos').hitTestable(), findsWidgets);
    });

    testWidgets('with reduced motion a notice says it instead of the deck', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await render(tester);
      await tester.tap(find.byKey(const ValueKey('active-workspace-label')));
      await tester.pumpAndSettle();
      await tester.tap(inSheet('Compartido'));
      await tester.pump();
      expect(dealing(tester), isFalse);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(label).data, 'Compartido');
      expect(find.text('Ahora estás en Compartido'), findsOneWidget);
    });

    testWidgets(
      'the deck deals the space being left and the card of the one chosen',
      (tester) async {
        await render(tester);
        await openSheet(tester);
        // Los colores de cada espacio, como se ven en la lista.
        Color colorIn(String row) => tileColor(
          tester,
          find.ancestor(of: inSheet(row), matching: find.byType(InkWell)).first,
        );
        final leaving = colorIn('Personal'), chosen = colorIn('Compartido');
        expect(leaving, isNot(chosen));
        await tester.tap(inSheet('Compartido'));
        await tester.pump();
        for (var frame = 0; frame < 45; frame++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        final screen = tester.getSize(find.byType(SpaceDeckStage));
        Finder card(Color color) => find.byWidgetPredicate((widget) {
          if (widget is! DecoratedBox) return false;
          final decoration = widget.decoration;
          return decoration is BoxDecoration &&
              decoration.color == color &&
              decoration.boxShadow != null;
        });
        // En el mazo, delante, la carta del espacio que se deja.
        expect(tester.getRect(card(leaving)), SpaceDeck.front(screen));
        // Y en el centro, la del elegido, con su icono y su nombre.
        final hero = card(chosen);
        expect(
          tester.getRect(hero).center.dx,
          moreOrLessEquals(screen.width / 2, epsilon: 1),
        );
        expect(
          tester.getRect(hero).center.dy,
          moreOrLessEquals(SpaceDeck.hero(screen).center.dy, epsilon: 1),
        );
        expect(
          find.descendant(of: hero, matching: find.text('Compartido')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: hero, matching: find.byType(SpaceTile)),
          findsOneWidget,
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets('the title rolls: one leaves before the next arrives', (
      tester,
    ) async {
      await render(tester);
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      final titles = find
          .descendant(
            of: find.byType(AppBar),
            matching: find.byType(AnimatedSwitcher),
          )
          .first;
      // Cuánto se ve un título y hacia dónde está desplazado (0 si no está).
      (double, double) state(String title) {
        final text = find.descendant(of: titles, matching: find.text(title));
        if (text.evaluate().isEmpty) return (0, 0);
        final fade = tester.widget<FadeTransition>(
          find.ancestor(of: text, matching: find.byType(FadeTransition)).first,
        );
        final slide = tester.widget<SlideTransition>(
          find.ancestor(of: text, matching: find.byType(SlideTransition)).first,
        );
        return (fade.opacity.value, slide.position.value.dy);
      }

      await tester.tap(tab('Más'));
      await tester.pump();
      var left = false, arrived = false;
      for (var ms = 0; ms <= TabSwitcher.duration.inMilliseconds; ms += 20) {
        final (old, up) = state('Movimientos');
        final (next, down) = state('Más');
        expect(old == 0 || next == 0, isTrue, reason: 'encimados a los $ms ms');
        if (old > 0 && old < 1) {
          left = true;
          expect(up, lessThan(0), reason: 'el que se va sube');
        }
        if (next > 0 && next < 1) {
          arrived = true;
          expect(down, greaterThan(0), reason: 'el que llega viene de abajo');
        }
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(left && arrived, isTrue);
      await tester.pumpAndSettle();
      expect(state('Más'), (1.0, 0.0));
      expect(state('Movimientos'), (0.0, 0.0));
    });

    testWidgets('a notice still up gives way to the register sheet', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await render(tester);
      await openSheet(tester);
      await tester.tap(inSheet('Compartido'));
      await tester.pumpAndSettle();
      await openSheet(tester);
      await tester.tap(inSheet('Personal'));
      await tester.pumpAndSettle();
      expect(find.text('Ahora estás en Personal'), findsOneWidget);
      // Taparía la última fila del teclado justo al ir a registrar.
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      expect(find.byType(MovementFlow), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('only currencies that can hold an account are offered', (
      tester,
    ) async {
      await render(tester);
      await create(tester, 'Viaje');
      final codes = [
        for (final chip in tester.widgetList<ChoiceChip>(
          inForm(find.byType(ChoiceChip)),
        ))
          (chip.label as Text).data,
      ];
      expect(codes, ['HNL', 'USD', 'EUR']);
      expect(find.text('Moneda · Lempira hondureño'), findsOneWidget);
      await press(tester, 'EUR');
      await press(tester, 'Crear');
      expect(repo.values.last.currency, 'EUR');
    });

    testWidgets('a space left in another currency shows it and what it means', (
      tester,
    ) async {
      repo.values[0] = const Workspace(
        id: 'one',
        name: 'Personal',
        currency: 'GTQ',
        role: 'owner',
      );
      await render(tester);
      await edit(tester, 'Personal');
      expect(inForm(find.widgetWithText(ChoiceChip, 'GTQ')), findsOneWidget);
      expect(
        find.textContaining('no se pueden crear cuentas en GTQ'),
        findsOneWidget,
      );
      expect(find.textContaining('no se convierten'), findsNothing);
      await press(tester, 'HNL');
      expect(find.textContaining('no se convierten'), findsOneWidget);
      await press(tester, 'Guardar');
      expect(repo.updates, [('one', 'Personal', 'HNL')]);
    });

    testWidgets('what the server refuses can be corrected and sent again', (
      tester,
    ) async {
      repo.createError = const ApiException('Revisa los datos.', status: 400);
      await render(tester);
      await create(tester, 'Viaje');
      await press(tester, 'Crear');
      expect(find.text('Revisa los datos.'), findsOneWidget);
      expect(enabled(tester), isTrue);
      repo.createError = null;
      await tester.enterText(inForm(find.byType(TextField)), 'Viaje a Roatán');
      await press(tester, 'Crear');
      expect(repo.values.last.name, 'Viaje a Roatán');
      expect(active(tester), 'new');
    });

    testWidgets('without an answer only the same can be retried', (
      tester,
    ) async {
      repo.createFails = true;
      await render(tester);
      await create(tester, 'Nuevo');
      await press(tester, 'Crear');
      expect(find.textContaining('no se duplica'), findsOneWidget);
      expect(enabled(tester), isFalse);
      // Un «espera un momento» no aclara si el primero llegó: sigue igual.
      repo
        ..createFails = false
        ..createError = const ApiException('Espera un momento.', status: 429);
      await press(tester, 'Reintentar');
      expect(find.text('Espera un momento.'), findsOneWidget);
      expect(enabled(tester), isFalse);
      // Un «esos datos no valen» sí: se pueden corregir.
      repo.createError = const ApiException('Revisa los datos.', status: 400);
      await press(tester, 'Reintentar');
      expect(enabled(tester), isTrue);
      expect(repo.attempts, hasLength(3));
      expect(repo.attempts.toSet(), hasLength(1));
    });

    testWidgets('leaving with the doubt looks whether it was created', (
      tester,
    ) async {
      repo.answerLost = true;
      await render(tester);
      await create(tester, 'Nuevo');
      await press(tester, 'Crear');
      await press(tester, 'Cancelar');
      expect(find.textContaining('No sabemos si «Nuevo»'), findsOneWidget);
      await press(tester, 'Descartar');
      // Se vuelve a la hoja, y ahí está.
      expect(find.byType(SpaceForm), findsNothing);
      expect(inSheet('Nuevo'), findsOneWidget);
      expect(active(tester), 'one');
    });

    testWidgets('cancelling a new space returns to the sheet', (tester) async {
      await render(tester);
      await openSheet(tester);
      await press(tester, 'Nuevo espacio');
      await press(tester, 'Crear');
      expect(find.text('Escribe un nombre.'), findsOneWidget);
      expect(repo.attempts, isEmpty);
      await press(tester, 'Cancelar');
      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(find.byType(SpacesSheet), findsOneWidget);
      expect(find.byType(SpaceForm), findsNothing);
    });

    testWidgets('a failed edit says so, and can be changed and saved', (
      tester,
    ) async {
      repo.updateError = const ApiException('Sin respuesta.');
      await render(tester);
      await edit(tester, 'Personal');
      await tester.enterText(inForm(find.byType(TextField)), 'Mi casa');
      await press(tester, 'Guardar');
      expect(
        find.textContaining('No pudimos confirmar los cambios'),
        findsOneWidget,
      );
      expect(find.textContaining('duplica'), findsNothing);
      expect(enabled(tester), isTrue);
      expect(typed(tester), 'Mi casa');
      repo.updateError = null;
      await tester.enterText(inForm(find.byType(TextField)), 'Mi casita');
      await press(tester, 'Guardar');
      expect(repo.updates.last, ('one', 'Mi casita', 'HNL'));
      // Sigue en la hoja, ya con el nombre nuevo.
      expect(inSheet('Mi casita'), findsOneWidget);
      expect(tester.widget<Text>(label).data, 'Mi casita');
    });

    testWidgets('looking at a space and leaving asks for nothing', (
      tester,
    ) async {
      await render(tester);
      await openSheet(tester);
      final reads = repo.reads;
      await tester.tap(find.byTooltip('Editar Personal'));
      await tester.pumpAndSettle();
      await press(tester, 'Cancelar');
      expect(find.text('¿Descartar cambios?'), findsNothing);
      await tester.tap(find.byTooltip('Editar Personal'));
      await tester.pumpAndSettle();
      await press(tester, 'Guardar');
      expect(find.byType(SpaceForm), findsNothing);
      expect(repo.reads, reads);
      expect(repo.updates, isEmpty);
    });

    testWidgets('the colour and icon are chosen here and kept on this phone', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await render(tester);
      await edit(tester, 'Personal');
      final bronze = cardPalette.last;
      await tester.ensureVisible(find.bySemanticsLabel('Color ${bronze.name}'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Color ${bronze.name}'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cambiar icono'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'avión');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Avión').last);
      await tester.pumpAndSettle();
      await press(tester, 'Guardar');
      expect(repo.updates, isEmpty);
      expect(await usage.spaceStyle('one'), (icon: 'plane', color: bronze.hex));
      final color = categoryColor(bronze.hex);
      expect(tileColor(tester, find.byType(SpacesSheet)), color);
      // También en la píldora de Más, y al volver a abrir la app.
      await render(tester);
      await tester.tap(tab('Más'));
      await tester.pumpAndSettle();
      expect(tileColor(tester, find.byType(AppBar)), color);
      semantics.dispose();
    });

    testWidgets('all the colours are in sight, none cut in half', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final width in [320.0, 360.0, 390.0, 412.0]) {
        await render(tester, size: Size(width, 844));
        await edit(tester, 'Personal');
        for (final color in cardPalette) {
          final box = tester.getRect(
            find.bySemanticsLabel('Color ${color.name}'),
          );
          expect(box.right, lessThanOrEqualTo(width - 20), reason: color.name);
          expect(box.width, greaterThanOrEqualTo(40));
          // En una fila, salvo en los teléfonos más estrechos.
          if (width > 320) {
            expect(
              box.top,
              tester
                  .getRect(
                    find.bySemanticsLabel('Color ${cardPalette.first.name}'),
                  )
                  .top,
              reason: '${color.name} a $width',
            );
          }
        }
        await press(tester, 'Cancelar');
      }
      semantics.dispose();
    });

    testWidgets('a new colour shows in the pill without leaving the sheet', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await render(tester);
      await tester.tap(tab('Más'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('active-workspace-pill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Editar Personal'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Color ${cardPalette[2].name}'));
      await press(tester, 'Guardar');
      expect(
        tileColor(tester, find.byType(AppBar)),
        categoryColor(cardPalette[2].hex),
      );
      semantics.dispose();
    });

    testWidgets('who only looks can still dress the space, not rename it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await render(tester);
      await edit(tester, 'Compartido');
      expect(inForm(find.byType(TextField)), findsNothing);
      expect(inForm(find.byType(ChoiceChip)), findsNothing);
      await tester.tap(find.bySemanticsLabel('Color ${cardPalette[1].name}'));
      await press(tester, 'Guardar');
      expect(repo.updates, isEmpty);
      expect((await usage.spaceStyle('two')).color, cardPalette[1].hex);
      semantics.dispose();
    });

    testWidgets('a new currency reopens the tabs without a loading screen', (
      tester,
    ) async {
      await render(tester);
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Billetera'));
      await tester.pumpAndSettle();
      final movements = find.byType(MovementsScreen, skipOffstage: false);
      expect(movements, findsOneWidget);
      final before = repo.calls.length;
      await edit(tester, 'Personal');
      await press(tester, 'USD');
      await press(tester, 'Guardar');
      expect(find.byType(SpacesSheet), findsOneWidget);
      expect(inSheet('USD · En uso'), findsOneWidget);
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.currency,
        'USD',
      );
      expect(repo.calls.length, greaterThan(before));
      // Las que no se ven esperan a que se vuelva a ellas para pedir lo suyo.
      expect(movements, findsNothing);
    });

    testWidgets('a space made elsewhere appears while the sheet is open', (
      tester,
    ) async {
      await render(tester);
      repo
        ..slowList = Completer()
        ..values.add(
          const Workspace(
            id: 'far',
            name: 'Negocio',
            currency: 'HNL',
            role: 'owner',
          ),
        );
      await openSheet(tester);
      expect(inSheet('Negocio'), findsNothing);
      repo.slowList!.complete(List.of(repo.values));
      await tester.pumpAndSettle();
      expect(inSheet('Negocio'), findsOneWidget);
    });

    testWidgets('an old answer does not undo what was just saved', (
      tester,
    ) async {
      await render(tester);
      final old = List.of(repo.values);
      repo.slowList = Completer();
      await edit(tester, 'Personal');
      await tester.enterText(inForm(find.byType(TextField)), 'Mi casa');
      await press(tester, 'Guardar');
      expect(inSheet('Mi casa'), findsOneWidget);
      repo.slowList!.complete(old);
      await tester.pumpAndSettle();
      expect(inSheet('Mi casa'), findsOneWidget);
    });

    testWidgets('without any space, the first one is made right there', (
      tester,
    ) async {
      repo.values.clear();
      await render(tester);
      await press(tester, 'Crear espacio');
      await tester.enterText(inForm(find.byType(TextField)), 'Personal');
      await press(tester, 'Crear');
      expect(active(tester), 'new');
      expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
    });
  });
}
