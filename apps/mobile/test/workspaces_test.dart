import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/workspace_repository.dart';
import 'package:money_manager/features/workspaces/workspace_selection.dart';
import 'package:money_manager/features/workspaces/workspaces_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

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
  bool createFails = false;
  @override
  Future<List<Workspace>> workspaces() async => List.of(values);
  @override
  Future<Workspace> create(
    String operation,
    String name,
    String currency,
    bool defaults,
  ) async {
    attempts.add(operation);
    if (createFails) throw const ApiException('Intenta nuevamente.');
    final space = Workspace(
      id: 'new',
      name: name,
      currency: currency,
      role: 'owner',
    );
    values.add(space);
    return space;
  }

  @override
  Future<void> update(String id, String name, String currency) async {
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
  for (final brightness in Brightness.values) {
    testWidgets('spaces and form fit at 200% text in ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = Spaces();
      repo.values[0] = const Workspace(
        id: 'one',
        name: 'Personal y gastos compartidos de la casa',
        currency: 'HNL',
        role: 'owner',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: WorkspacesScreen(
            finance: repo,
            repository: repo,
            active: 'one',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Crear espacio'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Guardar espacio'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
    });
  }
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
  testWidgets(
    'profile selector remembers selection and exposes workspace creation',
    (tester) async {
      final auth = FakeAuth('user');
      final session = SessionController(auth),
          theme = ThemeController(persist: false),
          repo = Spaces(),
          store = MemoryWorkspaceSelection();
      await store.save('user', 'two');
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: repo,
          workspaces: repo,
          workspaceSelection: store,
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
        'two',
      );
      await openWorkspacePicker(tester);
      expect(find.text('Crear espacio'), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleCheckBig), findsOneWidget);
      await press(tester, 'Personal');
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
        'one',
      );
      expect(await store.read('user'), 'one');
      await openWorkspacePicker(tester);
      await press(tester, 'Crear espacio');
      await tester.enterText(find.byType(TextFormField), 'Viaje');
      await press(tester, 'Guardar espacio');
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
        'new',
      );
      expect(await store.read('user'), 'new');
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      theme.dispose();
      await auth.events.close();
    },
  );
  testWidgets('each space is a white card, the active one marked in ink', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = Spaces();
    final theme = pistoTheme(Brightness.light);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: WorkspacesScreen(finance: repo, repository: repo, active: 'one'),
      ),
    );
    await tester.pumpAndSettle();
    // Cada espacio en su tarjeta blanca (sin borde), como los módulos de Más;
    // sin botones con contorno.
    expect(find.byType(Card), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    final cards = find.byWidgetPredicate(
      (w) =>
          w is Material &&
          w.borderRadius == BorderRadius.circular(24) &&
          w.color == theme.colorScheme.surfaceContainerLowest,
    );
    expect(cards, findsNWidgets(2));
    // El «+» es redondo; la barra amarilla de ancho completo ya no existe.
    expect(tester.getSize(find.byTooltip('Crear espacio')).width, lessThan(57));
    expect(find.widgetWithText(FilledButton, 'Crear espacio'), findsNothing);
    // «Espacio activo» va en una píldora de tinta, como la pestaña activa.
    final badge = find
        .ancestor(
          of: find.text('Espacio activo'),
          matching: find.byType(Container),
        )
        .first;
    expect(
      (tester.widget<Container>(badge).decoration as BoxDecoration).color,
      theme.colorScheme.onSurface,
    );
  });

  testWidgets(
    'workspace creation uses stable retry ID and edit respects roles',
    (tester) async {
      final repo = Spaces()..createFails = true;
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspacesScreen(
            finance: repo,
            repository: repo,
            active: 'one',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsOneWidget);
      await tester.tap(find.byTooltip('Crear espacio'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Nuevo');
      await press(tester, 'Guardar espacio');
      await press(tester, 'Reintentar');
      expect(repo.attempts.length, 2);
      expect(repo.attempts[0], repo.attempts[1]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('¿Descartar cambios?'), findsOneWidget);
      await press(tester, 'Continuar editando');
      expect(find.text('Moneda base'), findsOneWidget);
    },
  );

  testWidgets('a new space can use any currency, found by name', (
    tester,
  ) async {
    final repo = Spaces();
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspacesScreen(finance: repo, repository: repo, active: 'one'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Crear espacio'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Viaje');
    await tester.tap(find.text('HNL · Lempira hondureño'));
    await tester.pumpAndSettle();
    // Sin tildes y por nombre, como en el resto de selectores.
    await tester.enterText(find.byType(TextField).last, 'quetzal');
    await tester.pumpAndSettle();
    await tester.tap(find.text('GTQ · Quetzal guatemalteco'));
    await tester.pumpAndSettle();
    expect(find.text('GTQ · Quetzal guatemalteco'), findsOneWidget);
    await press(tester, 'Guardar espacio');
    expect(repo.values.last.currency, 'GTQ');
  });
}
