import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'movements_test.dart' show FakeMovements;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth, FakeFinance;

class ViewerFinance extends FakeFinance {
  @override
  Future<List<Workspace>> workspaces() async => const [
    Workspace(id: 'one', name: 'Personal', currency: 'HNL', role: 'viewer'),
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
      MoneyManagerApp(
        session: session,
        repository: finance,
        theme: theme,
        movements: full ? movements : null,
        statistics: full ? statistics : null,
      ),
    );
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    session.dispose();
    theme.dispose();
    await auth.events.close();
  });

  testWidgets('the bottom bar reaches every main section in one tap', (
    tester,
  ) async {
    await render(tester);
    for (final label in ['Inicio', 'Movimientos', 'Estadísticas', 'Más']) {
      expect(tab(label), findsOneWidget);
    }
    expect(find.text('Saldo total'), findsOneWidget);
    await tester.tap(tab('Movimientos'));
    await tester.pumpAndSettle();
    // El botón flotante sustituye al botón «Nuevo movimiento» de la lista.
    expect(find.text('Nuevo movimiento'), findsNothing);
    expect(find.byTooltip('Registrar movimiento'), findsOneWidget);
    await tester.tap(tab('Estadísticas'));
    await tester.pumpAndSettle();
    expect(find.text('30 días'), findsOneWidget);
    await tester.tap(tab('Más'));
    await tester.pumpAndSettle();
    expect(find.text('Cuentas'), findsOneWidget);
    expect(find.text('Categorías'), findsOneWidget);
    expect(find.text('Apariencia'), findsOneWidget);
    expect(find.text('Acerca de Pisto'), findsOneWidget);
  });

  testWidgets('without optional modules the bar only shows what exists', (
    tester,
  ) async {
    await render(tester, full: false);
    expect(tab('Movimientos'), findsNothing);
    expect(tab('Estadísticas'), findsNothing);
    expect(tab('Inicio'), findsOneWidget);
    expect(tab('Más'), findsOneWidget);
    expect(find.byTooltip('Registrar movimiento'), findsNothing);
  });

  testWidgets('back returns to Inicio before leaving the app', (tester) async {
    await render(tester);
    await tester.tap(tab('Estadísticas'));
    await tester.pumpAndSettle();
    expect(find.text('30 días'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('30 días'), findsNothing);
    expect(find.text('Saldo total'), findsOneWidget);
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

  testWidgets(
    'a category from Estadísticas opens Movimientos already filtered',
    (tester) async {
      tester.view.physicalSize = const Size(900, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await render(tester);
      await tester.tap(tab('Estadísticas'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();
      // Ya estamos en Movimientos: categoría, fechas y tipo aplicados.
      expect(find.byTooltip('Filtros · 3'), findsOneWidget);
      final query = movements.filters.last;
      expect(query['kind'], 'expense');
      expect(query['categoryId'], 'food');
      expect(query['from'], isNotNull);
      expect(query['to'], isNotNull);
      // Elegir Movimientos a mano parte de cero.
      await tester.tap(tab('Inicio'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      expect(movements.filters.last.containsKey('categoryId'), isFalse);
      expect(find.byTooltip('Filtros'), findsOneWidget);
    },
  );

  testWidgets('Inicio links to the full list of movements', (tester) async {
    tester.view.physicalSize = const Size(900, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await render(tester);
    expect(find.text('Últimos movimientos'), findsOneWidget);
    await tester.ensureVisible(find.text('Ver todos'));
    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    expect(find.text('Todos'), findsOneWidget);
    expect(find.byTooltip('Filtros'), findsOneWidget);
  });

  testWidgets('Más leads to "Acerca de Pisto" with the tagline', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(tab('Más'));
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
    await tester.tap(tab('Inicio'));
    await tester.pumpAndSettle();
    expect(finance.calls.length, greaterThan(before));
  });

  testWidgets('the add button is available to editors and opens the form', (
    tester,
  ) async {
    await render(tester);
    expect(find.byTooltip('Registrar movimiento'), findsOneWidget);
    await tester.tap(find.byTooltip('Registrar movimiento'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo movimiento'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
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
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  group('the + button', () {
    for (final (name, size) in [
      ('on a large phone', const Size(412, 892)),
      ('on a small phone', const Size(320, 640)),
    ]) {
      testWidgets('is large and sits proud of the bar $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await render(tester);
        final fab = tester.getRect(find.byType(FloatingActionButton));
        final bar = tester.getRect(find.byType(PistoNavBar));
        expect(
          fab.size,
          const Size(newMovementButtonSize, newMovementButtonSize),
        );
        // El botón sobresale unos 10 px de la isla, que empieza 16 px bajo el
        // borde de la barra: queda a ≈ 6 px de ese borde, sin salirse de ella.
        final inset = fab.top - bar.top;
        expect(inset, inInclusiveRange(4, 10));
        expect(fab.bottom, lessThan(bar.bottom));
        expect(fab.center.dx, closeTo(bar.center.dx, 0.5));
        expect(tab('Inicio'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(PistoNavBar),
            matching: find.text('Inicio'),
          ),
          findsNothing,
        );
        // Ningún botón de la barra queda debajo del suyo.
        final buttons = find.descendant(
          of: find.byType(PistoNavBar),
          matching: find.byType(InkWell),
        );
        expect(buttons, findsNWidgets(4));
        for (final element in buttons.evaluate()) {
          final rect = tester.getRect(find.byWidget(element.widget));
          expect(rect.overlaps(fab), isFalse, reason: '$rect pisa $fab');
        }
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        expect(find.text('Nuevo movimiento'), findsOneWidget);
      });
    }
  });
}
