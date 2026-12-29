import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/movements/movement_flow.dart';
import 'package:money_manager/features/movements/movement_filters.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/brand/pisto_logo.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/statistics/category_breakdown.dart';
import 'package:money_manager/features/statistics/category_notes_sheet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'movement_filter_helpers.dart';
import 'movements_test.dart' show FakeMovements;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth, FakeFinance;

import 'package:money_manager/core/motion/page_transitions.dart';
import 'package:money_manager/core/widgets/pressable.dart';
import 'package:money_manager/core/widgets/title_bar.dart';

class ViewerFinance extends FakeFinance {
  @override
  Future<List<Workspace>> workspaces() async => const [
    Workspace(id: 'one', name: 'Personal', currency: 'HNL', role: 'viewer'),
  ];
}

class TwoAccountsFinance extends FakeFinance {
  @override
  Future<List<Account>> accounts(String id) async => [
    for (final (name, balance, color) in [
      ('Banco', 9000, '#1f3fa0'),
      ('Ahorros', 5000, '#8e2f5a'),
    ])
      Account(
        id: name,
        name: name,
        currency: 'HNL',
        balance: BigInt.from(balance),
        included: true,
        archived: false,
        kind: 'bank',
        color: color,
      ),
  ];
}

class LongWorkspaceFinance extends FakeFinance {
  @override
  Future<List<Workspace>> workspaces() async => const [
    Workspace(
      id: 'one',
      name: 'Personal y gastos compartidos de la casa',
      currency: 'HNL',
      role: 'owner',
    ),
    Workspace(id: 'two', name: 'Respaldo', currency: 'USD', role: 'owner'),
  ];
}

void main() {
  Finder tab(String label) => find.descendant(
    of: find.byType(PistoNavBar),
    matching: find.byTooltip(label),
  );
  late FakeAuth auth;
  late FakeFinance finance;
  late SessionController session;
  late ThemeController theme;
  late FakeMovements movements;
  late FakeStatistics statistics;
  final captureKey = GlobalKey();

  Future<void> render(
    WidgetTester tester, {
    FakeFinance? repository,
    bool full = true,
  }) async {
    auth = FakeAuth('user');
    finance = repository ?? FakeFinance();
    session = SessionController(auth);
    theme = ThemeController(persist: false);
    movements = FakeMovements();
    statistics = FakeStatistics();
    await tester.pumpWidget(
      RepaintBoundary(
        key: captureKey,
        child: MoneyManagerApp(
          session: session,
          repository: finance,
          theme: theme,
          movements: full ? movements : null,
          statistics: full ? statistics : null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    session.dispose();
    theme.dispose();
    await auth.events.close();
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'header and profile fit a small phone at 200% text in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await render(tester, repository: LongWorkspaceFinance(), full: false);
        await theme.setMode(
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        );
        await tester.pumpAndSettle();
        final label = find.byKey(const ValueKey('active-workspace-label'));
        expect(label, findsOneWidget);
        expect(
          tester.getRect(label).top,
          greaterThan(tester.getRect(find.byType(PistoLogo)).bottom),
        );
        expect(
          find.ancestor(of: label, matching: find.byType(TextButton)),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Mi cuenta'));
        await tester.pumpAndSettle();
        expect(find.text('Cambiar espacio'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Oscuro'));
        await tester.tap(find.text('Oscuro'));
        await tester.pumpAndSettle();
        expect(theme.mode, ThemeMode.dark);
        await tester.ensureVisible(find.text('Cambiar espacio'));
        await tester.tap(find.text('Cambiar espacio'));
        await tester.pumpAndSettle();
        expect(find.byIcon(LucideIcons.check), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Respaldo'),
          140,
          scrollable: find
              .descendant(
                of: find.byType(ListView).last,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.tap(find.text('Respaldo').last);
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(label).data, 'Respaldo');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the bottom bar reaches every main section in one tap', (
    tester,
  ) async {
    await render(tester);
    for (final label in ['Billetera', 'Movimientos', 'Estadísticas', 'Más']) {
      expect(tab(label), findsOneWidget);
    }
    expect(find.text('Tienes en total'), findsOneWidget);
    await tester.tap(tab('Movimientos'));
    await tester.pumpAndSettle();
    // El botón flotante sustituye al botón «Nuevo movimiento» de la lista.
    expect(find.text('Nuevo movimiento'), findsNothing);
    expect(find.byTooltip('Registrar movimiento'), findsOneWidget);
    await tester.tap(tab('Estadísticas'));
    await tester.pumpAndSettle();
    expect(find.text('Semana'), findsOneWidget);
    await tester.tap(tab('Más'));
    await tester.pumpAndSettle();
    expect(find.text('Cuentas'), findsOneWidget);
    expect(find.text('Categorías'), findsOneWidget);
    expect(find.text('Apariencia'), findsOneWidget);
    // Dos fichas, Cuentas y Categorías; la app (Apariencia, Juegos, Acerca de)
    // en la lista de debajo. Sin respaldos conectados no hay fila vacía.
    expect(find.text('Respaldos'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Cuentas')).dy,
      tester.getTopLeft(find.text('Categorías')).dy,
    );
    expect(
      tester.getTopLeft(find.text('Categorías')).dy,
      lessThan(tester.getTopLeft(find.text('Apariencia')).dy),
    );
    // Al final de la lista: se desplaza hasta verlo.
    await tester.scrollUntilVisible(
      find.text('Acerca de Pisto'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Juegos'), findsOneWidget);
    expect(find.text('Acerca de Pisto'), findsOneWidget);
  });

  testWidgets('without optional modules the bar only shows what exists', (
    tester,
  ) async {
    await render(tester, full: false);
    expect(tab('Movimientos'), findsNothing);
    expect(tab('Estadísticas'), findsNothing);
    expect(tab('Billetera'), findsOneWidget);
    expect(tab('Más'), findsOneWidget);
    expect(find.byTooltip('Registrar movimiento'), findsNothing);
  });

  testWidgets('back returns to Inicio before leaving the app', (tester) async {
    await render(tester);
    await tester.tap(tab('Estadísticas'));
    await tester.pumpAndSettle();
    expect(find.text('Semana'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Semana'), findsNothing);
    expect(find.text('Tienes en total'), findsOneWidget);
  });

  testWidgets('back from a module returns to Más, not to Inicio', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(tab('Más'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Nueva cuenta'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Nueva cuenta'), findsNothing);
    expect(find.text('Categorías'), findsOneWidget);
  });

  testWidgets('Cuentas and Categorías grow from their card; the rest slide', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(tab('Más'));
    await tester.pumpAndSettle();
    for (final (module, grows) in [
      ('Cuentas', true),
      ('Categorías', true),
      ('Apariencia', false),
    ]) {
      await tester.ensureVisible(find.text(module));
      await tester.pumpAndSettle();
      final card = find.ancestor(
        of: find.text(module),
        matching: find.byType(Pressable),
      );
      final from = grows ? tester.getRect(card.first) : null;
      await tester.tap(find.text(module));
      await tester.pump();
      await tester.pump();
      final route = ModalRoute.of(tester.element(find.byType(PistoPage).last));
      expect(route is GrowPageRoute, grows, reason: module);
      if (route is GrowPageRoute) {
        expect(route.origin, from, reason: module);
        expect(route.radius, 20);
      }
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PistoPage), findsNothing);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'Más keeps an opaque $brightness background during navigation',
      (tester) async {
        await render(tester);
        await theme.setMode(
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        );
        await tester.pumpAndSettle();
        await tester.tap(tab('Más'));
        await tester.pumpAndSettle();
        final background = pistoTheme(brightness).scaffoldBackgroundColor;

        Future<void> checkFrames(String direction) async {
          for (var frame = 0; frame < 13; frame++) {
            await tester.pump(const Duration(milliseconds: 40));
            final boundary =
                captureKey.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
            final pixels = await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 1);
              final bytes = (await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              // Borde vacío: detecta incluso un fondo transparente que en el
              // dispositivo deja ver el blanco de la superficie nativa. Arriba
              // del todo, donde ninguna de las dos pantallas pinta nada aunque
              // se deslicen de lado. A la derecha, por donde entra la nueva:
              // el color es exacto. A la izquierda queda la de debajo, que se
              // oscurece un poco mientras la tapan: ahí solo se exige opaca.
              Color at(int x) {
                final offset = (2 * image.width + x) * 4;
                return Color.fromARGB(
                  bytes.getUint8(offset + 3),
                  bytes.getUint8(offset),
                  bytes.getUint8(offset + 1),
                  bytes.getUint8(offset + 2),
                );
              }

              final colors = (at(image.width - 1), at(0));
              image.dispose();
              return colors;
            });
            final reason = '$direction, frame $frame';
            final (pixel, left) = pixels!;
            expect(pixel.a, 1, reason: reason);
            expect(left.a, 1, reason: reason);
            // El fundido puede redondear cada canal un nivel de 8 bits.
            for (final (actual, expected) in [
              (pixel.r, background.r),
              (pixel.g, background.g),
              (pixel.b, background.b),
            ]) {
              expect(
                actual,
                closeTo(expected, 1 / 255 + .00001),
                reason: reason,
              );
            }
          }
          await tester.pumpAndSettle();
        }

        for (final module in [
          'Cuentas',
          'Categorías',
          'Apariencia',
          'Acerca de Pisto',
        ]) {
          await tester.ensureVisible(find.text(module));
          await tester.tap(find.text(module));
          await tester.pump();
          await checkFrames('Abrir $module');
          await tester.binding.handlePopRoute();
          await tester.pump();
          await checkFrames('Volver de $module');
        }
      },
    );
  }

  testWidgets(
    'a category from Estadísticas opens Movimientos already filtered',
    (tester) async {
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await render(tester);
      await tester.tap(tab('Estadísticas'));
      await tester.pumpAndSettle();
      // La primera fila de «En qué se fue».
      await tester.tap(
        find
            .descendant(
              of: find.byType(CategoryBreakdown),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      // La categoría abre su detalle por nota; de ahí se va a sus movimientos.
      await tester.tap(
        find.descendant(
          of: find.byType(CategoryNotesSheet),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();
      // Ya estamos en Movimientos: categoría, fechas y tipo aplicados.
      expect(find.byKey(movementFilterClearKey('fecha')), findsOneWidget);
      expect(find.byKey(movementFilterClearKey('categoría')), findsOneWidget);
      final query = movements.filters.last;
      expect(query['kind'], 'expense');
      expect(query['categoryId'], 'food');
      expect(query['from'], isNotNull);
      expect(query['to'], isNotNull);
      // Elegir Movimientos a mano parte de cero.
      await tester.tap(tab('Billetera'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      expect(movements.filters.last.containsKey('categoryId'), isFalse);
      expect(find.text('Quitar filtros'), findsNothing);
    },
  );

  testWidgets('Inicio links to the full list of movements', (tester) async {
    tester.view.physicalSize = const Size(900, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await render(tester);
    await tester.ensureVisible(find.text('Ver los 26'));
    await tester.tap(find.text('Ver los 26'));
    await tester.pumpAndSettle();
    expect(filterLabel(tester, 'tipo'), 'Tipo');
    // Con una sola cuenta son todos: la lista abre sin filtrar.
    expect(movements.filters.last['accountId'], isNull);
    expect(find.text('Quitar filtros'), findsNothing);
  });

  testWidgets('Más leads to "Acerca de Pisto" with the tagline', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(tab('Más'));
    await tester.pumpAndSettle();
    // Al final de «Más»: se centra para que no quede bajo la barra inferior.
    await tester.scrollUntilVisible(
      find.text('Acerca de Pisto'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Acerca de Pisto')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acerca de Pisto'));
    await tester.pumpAndSettle();
    expect(find.text('Tu pisto, en orden'), findsOneWidget);
    expect(find.text('Tus datos'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Categorías'), findsOneWidget);
  });

  testWidgets('tapping the current tab refreshes its data', (tester) async {
    await render(tester);
    final before = finance.calls.length;
    await tester.tap(tab('Billetera'));
    await tester.pumpAndSettle();
    expect(finance.calls.length, greaterThan(before));
  });

  testWidgets('the add button is available to editors and opens the form', (
    tester,
  ) async {
    await render(tester);
    expect(find.byTooltip('Registrar movimiento'), findsOneWidget);
    // Directo al registro, en Gasto: lo que más se anota.
    await tester.tap(find.byTooltip('Registrar movimiento'));
    await tester.pumpAndSettle();
    expect(find.byKey(movementFlowScreenKey), findsOneWidget);
    expect(find.text('Escribe el importe'), findsOneWidget);
  });

  testWidgets('viewers cannot add movements', (tester) async {
    await render(tester, repository: ViewerFinance());
    expect(find.byTooltip('Registrar movimiento'), findsNothing);
  });

  testWidgets('account sheet shows identity, theme and sign out', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.byTooltip('Mi cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('test@example.invalid'), findsOneWidget);
    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(theme.mode, ThemeMode.dark);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    // Un toque no basta: pregunta, y cancelar deja todo como estaba.
    expect(find.text('¿Cerrar sesión?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión'), findsNothing);
    await tester.tap(find.byTooltip('Mi cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  group('the bar', () {
    for (final (name, size) in [
      ('on a large phone', const Size(412, 892)),
      ('on a small phone', const Size(320, 640)),
    ]) {
      testWidgets('keeps the + in the centre $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await render(tester);
        final plus = tester.getRect(find.byType(NewMovementButton));
        expect(plus.center.dx, closeTo(size.width / 2, .5));
        expect(
          plus.left,
          greaterThanOrEqualTo(tester.getRect(tab('Movimientos')).right - .01),
        );
        expect(
          plus.right,
          lessThanOrEqualTo(tester.getRect(tab('Estadísticas')).left + .01),
        );
        // Cambiar de pestaña no mueve el «+» ni las demás.
        final more = tester.getRect(tab('Más'));
        await tester.tap(tab('Estadísticas'));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(NewMovementButton)), plus);
        expect(tester.getRect(tab('Más')), more);
        await tester.tap(find.byType(NewMovementButton));
        await tester.pumpAndSettle();
        expect(find.byKey(movementFlowScreenKey), findsOneWidget);
      });
    }

    Finder bar() => find.byKey(navIslandKey);
    final list = find.byType(Scrollable).hitTestable();

    testWidgets('floats over the list, whose last row still clears it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await render(tester);
      await tester.tap(tab('Más'));
      await tester.pumpAndSettle();
      // La lista llega hasta el borde de abajo: pasa por detrás de la barra.
      expect(tester.getRect(list.first).bottom, 700);
      await tester.fling(list.first, const Offset(0, -900), 3000);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Acerca de Pisto')).bottom,
        lessThan(tester.getRect(bar()).top),
      );
    });

    testWidgets('shrinks going down and comes back going up or elsewhere', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await render(tester);
      await tester.tap(tab('Más'));
      await tester.pumpAndSettle();
      final full = tester.getRect(bar()).width;
      Future<double> drag(double by) async {
        await tester.drag(list.first, Offset(0, by));
        await tester.pumpAndSettle();
        return tester.getRect(bar()).width;
      }

      expect(await drag(-160), closeTo(full * .94, .5));
      expect(await drag(60), closeTo(full, .1));
      expect(await drag(-60), closeTo(full * .94, .5));
      await tester.tap(tab('Billetera'));
      await tester.pumpAndSettle();
      expect(tester.getRect(bar()).width, closeTo(full, .1));
    });

    testWidgets('wears the colour of the account in front of the wallet', (
      tester,
    ) async {
      await render(tester, repository: TwoAccountsFinance());
      Color? worn() =>
          tester.widget<PistoNavBar>(find.byType(PistoNavBar)).account;
      // Delante, la de más saldo; al traer la otra, la barra cambia con ella.
      expect(worn(), const Color(0xFF1F3FA0));
      await tester.tap(find.text('Ahorros').first);
      await tester.pumpAndSettle();
      expect(worn(), const Color(0xFF8E2F5A));
      await tester.tap(tab('Estadísticas'));
      await tester.pumpAndSettle();
      expect(worn(), const Color(0xFF8E2F5A));
    });
  });
}
