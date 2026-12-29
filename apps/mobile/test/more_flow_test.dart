import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/avatar/avatar.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/backups/backups_screen.dart';
import 'package:money_manager/features/categories/categories_screen.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/inbox/pending_screen.dart';
import 'package:money_manager/features/profile/profile_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/more_screen.dart';
import 'package:money_manager/features/workspaces/workspace_repository.dart';
import 'package:money_manager/features/workspaces/spaces_sheet.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/core/widgets/row_card.dart';

import 'backups_test.dart' show Backups, Files;
import 'catalog_test.dart' show CatalogFake;
import 'movements_test.dart' show FakeMovements;
import 'pending_inbox_test.dart' show FakeInbox, notice;
import 'settings_test.dart' show FakeSettings;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth;

/// Un servidor de mentira que tarda un poco, como el de verdad: si algo vuelve a
/// cargarse, se nota.
class SlowFinance extends CatalogFake implements WorkspaceRepository {
  int reads = 0;
  final spaces = [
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

  Future<T> _late<T>(T Function() answer) =>
      Future.delayed(const Duration(milliseconds: 300), () {
        reads++;
        return answer();
      });

  @override
  Future<List<Workspace>> workspaces() => _late(() => List.of(spaces));
  @override
  Future<List<Account>> accounts(String workspaceId) =>
      _late(() => List.of(accountRows));
  @override
  Future<List<Category>> categories(String workspaceId) =>
      _late(() => List.of(categoryRows));
  @override
  Future<Workspace> create(String op, String name, String currency, bool _) =>
      throw UnimplementedError();
  @override
  Future<void> update(String id, String name, String currency) async {
    final index = spaces.indexWhere((space) => space.id == id);
    spaces[index] = Workspace(
      id: id,
      name: name,
      currency: currency,
      role: spaces[index].role,
    );
  }
}

void main() {
  late FakeAuth auth;
  late SessionController session;
  late ThemeController theme;
  late SlowFinance finance;
  late FakeMovements movements;
  late FakeStatistics statistics;
  late FakeSettings settings;
  late MemoryUsageStore usage;

  Finder tab(String label) => find.descendant(
    of: find.byType(PistoNavBar),
    matching: find.byTooltip(label),
  );

  Future<void> render(
    WidgetTester tester, {
    FakeInbox? inbox,
    Size size = const Size(390, 844),
    int? backupDaysAgo,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    auth = FakeAuth('user');
    session = SessionController(auth);
    theme = ThemeController(persist: false);
    movements = FakeMovements();
    statistics = FakeStatistics();
    settings = FakeSettings();
    usage = MemoryUsageStore();
    if (backupDaysAgo != null) {
      await usage.saveLastBackup(
        'one',
        DateTime.now().subtract(Duration(days: backupDaysAgo)),
      );
    }
    finance = SlowFinance();
    finance.accountRows.add(
      Account(
        id: 'cash',
        name: 'Efectivo',
        currency: 'HNL',
        balance: BigInt.from(2500),
        included: true,
        archived: false,
        kind: 'cash',
      ),
    );
    finance.categoryRows.addAll([
      for (var i = 10; i < 40; i++)
        Category(
          id: '$i',
          name: 'Categoría $i',
          kind: 'expense',
          color: '#d9622b',
          icon: 'house',
          archived: false,
        ),
    ]);
    await tester.pumpWidget(
      MoneyManagerApp(
        session: session,
        repository: finance,
        theme: theme,
        movements: movements,
        statistics: statistics,
        settings: settings,
        usage: usage,
        workspaces: finance,
        backups: Backups(),
        backupFiles: Files()..saved = true,
        inbox: inbox,
      ),
    );
    await tester.pumpAndSettle();
    // Todas las pestañas ya abiertas: son las que se pondrían al día.
    await tester.tap(tab('Movimientos'));
    await tester.pumpAndSettle();
    await tester.tap(tab('Estadísticas'));
    await tester.pumpAndSettle();
    await tester.tap(tab('Más'));
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    session.dispose();
    theme.dispose();
    await auth.events.close();
  });

  /// Todo lo que se le ha pedido al servidor.
  int requests() =>
      finance.reads +
      movements.filters.length +
      statistics.requests.length +
      statistics.balanceRequests.length;

  /// Pasa por las demás pestañas y vuelve a Más: una que quedó por poner al día
  /// lo hace al mostrarse.
  Future<void> visitTabs(WidgetTester tester) async {
    for (final label in ['Billetera', 'Movimientos', 'Estadísticas', 'Más']) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
    }
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('a new name shows in Más and in the avatar at once', (
    tester,
  ) async {
    await render(tester);
    expect(find.text('Marvin'), findsOneWidget);
    await tester.tap(find.text('Marvin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Zoila');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(settings.profileValues, ['Zoila', 'UTC']);
    await back(tester);
    expect(find.byType(ProfileScreen), findsNothing);
    expect(find.text('Zoila'), findsOneWidget);
    expect(find.text('Marvin'), findsNothing);
    await tester.tap(tab('Billetera'));
    await tester.pumpAndSettle();
    final avatar = tester.widget<PistoAvatar>(
      find.descendant(
        of: find.byTooltip('Mi cuenta'),
        matching: find.byType(PistoAvatar),
      ),
    );
    expect(avatar.initial, 'Z');
  });

  testWidgets('modules that change nothing do not ask for anything again', (
    tester,
  ) async {
    await render(tester);
    final before = requests();
    for (final (option, closed) in [
      ('Apariencia', 'Tema'),
      ('Seguridad', 'Seguridad'),
      ('Juegos', 'Juegos'),
      ('Acerca de Pisto', 'Tu pisto, en orden'),
    ]) {
      await tester.ensureVisible(find.text(option));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      // Las mascotas de Juegos no paran: avances fijos.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text(closed).hitTestable(),
        findsWidgets,
        reason: 'se abrió $option',
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(requests(), before, reason: option);
      await visitTabs(tester);
      expect(requests(), before, reason: '$option, al pasar por las pestañas');
    }
  });

  testWidgets('looking at Cuentas or Categorías leaves the tabs alone', (
    tester,
  ) async {
    await render(tester);
    final lists = movements.filters.length;
    final figures = statistics.requests.length;
    await tester.tap(find.text('Categorías'));
    await tester.pumpAndSettle();
    await back(tester);
    // Tampoco abrir una cuenta y volver.
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    final seen = movements.filters.length;
    await back(tester);
    await back(tester);
    await visitTabs(tester);
    expect(movements.filters.length, seen);
    expect(seen, lists + 2, reason: 'los suyos y los del mes');
    expect(
      statistics.requests.length,
      figures + 1,
      reason: 'lo del mes, para la lista de Categorías',
    );
    // En cambio, si algo cambió, todo se pone al día.
    await tester.tap(find.text('Categorías'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Categoría 10'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Otro nombre');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await back(tester);
    final asked = statistics.requests.length;
    await back(tester);
    await visitTabs(tester);
    expect(statistics.requests.length, greaterThan(asked));
  });

  testWidgets('leaving Espacios untouched does not reload the app', (
    tester,
  ) async {
    await render(tester);
    final before = requests();
    await tester.tap(find.byKey(const ValueKey('active-workspace-pill')));
    await tester.pumpAndSettle();
    expect(find.byType(SpacesSheet), findsOneWidget);
    final inside = requests();
    await tester.binding.handlePopRoute();
    // Más sigue ahí desde el primer cuadro: ni pantalla de carga ni otra vez
    // todo desde cero.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(MoreScreen), findsOneWidget, reason: 'cuadro $i');
    }
    await tester.pumpAndSettle();
    await visitTabs(tester);
    expect(requests(), inside);
    // Solo la hoja leyó la lista de espacios.
    expect(inside - before, lessThanOrEqualTo(1));
  });

  testWidgets('leaving Respaldos without importing does not reload the app', (
    tester,
  ) async {
    await render(tester);
    final before = requests();
    await tester.tap(find.text('Respaldos'));
    await tester.pumpAndSettle();
    expect(find.byType(BackupsScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(MoreScreen), findsOneWidget, reason: 'cuadro $i');
    }
    await tester.pumpAndSettle();
    await visitTabs(tester);
    expect(requests(), before);
  });

  testWidgets('a backup made here shows in Más when it was', (tester) async {
    await render(tester);
    expect(find.text('Aún ninguno'), findsOneWidget);
    await tester.tap(find.text('Respaldos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar respaldo'));
    await tester.pumpAndSettle();
    await back(tester);
    expect(find.text('Hoy'), findsOneWidget);
    expect(await usage.lastBackup('one'), isNotNull);
    expect(await usage.lastBackup('two'), isNull);
  });

  testWidgets('a backup older than thirty days stands out in Más', (
    tester,
  ) async {
    Color? shown(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;
    await render(tester, backupDaysAgo: 12);
    final scheme = Theme.of(tester.element(find.text('Respaldos'))).colorScheme;
    expect(shown('Hace 12 días'), scheme.onSurfaceVariant);
    await tester.pumpWidget(const SizedBox());
    await render(tester, backupDaysAgo: 45);
    expect(
      shown('Hace 45 días'),
      attentionColor(tester.element(find.text('Respaldos'))),
    );
  });

  testWidgets('the space changes from the top of Más in two taps', (
    tester,
  ) async {
    await render(tester);
    final pill = find.byKey(const ValueKey('active-workspace-pill'));
    expect(tester.widget<Text>(pill).data, 'Personal');
    // A la altura del título y a su derecha; el avatar repetido ya no está.
    expect(find.byTooltip('Mi cuenta'), findsNothing);
    await tester.tap(pill);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compartido'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(pill).data, 'Compartido');
    expect(find.byType(MoreScreen), findsOneWidget);
    // En las demás pestañas, el avatar de siempre.
    await tester.tap(tab('Billetera'));
    await tester.pumpAndSettle();
    expect(pill, findsNothing);
    expect(find.byTooltip('Mi cuenta'), findsOneWidget);
  });

  testWidgets('renaming the space shows in the pill without a reload', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.byKey(const ValueKey('active-workspace-pill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar Personal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Mi casa');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(MoreScreen), findsOneWidget, reason: 'cuadro $i');
    }
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('active-workspace-pill')))
          .data,
      'Mi casa',
    );
  });

  testWidgets('Más signs out from the profile, and asks first', (tester) async {
    await render(tester);
    expect(find.text('Cerrar sesión'), findsNothing);
    await tester.tap(find.text('Marvin'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cerrar sesión?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(auth.userId, 'user');
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(auth.userId, isNull);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('changing the password keeps the session and the page', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.text('Marvin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar contraseña'));
    await tester.pumpAndSettle();
    for (final (i, text) in [
      'la-de-ahora',
      'otra-nueva',
      'otra-nueva',
    ].indexed) {
      await tester.enterText(find.byType(TextFormField).at(i), text);
    }
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Cambiar'));
    await tester.pumpAndSettle();
    expect(auth.passwords, ['otra-nueva']);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Contraseña cambiada.'), findsOneWidget);
  });

  testWidgets('bank notices: the strip counts them and leads to them', (
    tester,
  ) async {
    await render(tester, inbox: FakeInbox([notice('a'), notice('b')]));
    final strip = find.text('2 avisos del banco por confirmar');
    expect(strip, findsOneWidget);
    await tester.tap(strip);
    await tester.pumpAndSettle();
    expect(find.byType(PendingScreen), findsOneWidget);
  });

  testWidgets('without notices they can still be connected from Más', (
    tester,
  ) async {
    await render(tester, inbox: FakeInbox([]));
    expect(find.textContaining('avisos del banco por'), findsNothing);
    await tester.tap(find.text('Avisos del banco'));
    await tester.pumpAndSettle();
    expect(find.byType(PendingScreen), findsOneWidget);
  });

  testWidgets('closing a category near the end keeps the list where it was', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.text('Categorías'));
    await tester.pumpAndSettle();
    final list = find
        .descendant(
          of: find.byType(CategoriesScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    double offset() => tester.state<ScrollableState>(list).position.pixels;
    await tester.scrollUntilVisible(
      find.text('Categoría 38'),
      300,
      scrollable: list,
    );
    await tester.pumpAndSettle();
    final before = offset();
    expect(before, greaterThan(400));
    // Guardar vuelve a leer la lista: ni esqueleto ni salto arriba.
    await tester.tap(find.text('Categoría 38'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Categoría 38 b');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.bySemanticsLabel('Cargando categorías'), findsNothing);
      expect(offset(), before, reason: 'cuadro $i');
    }
    await tester.pumpAndSettle();
    expect(offset(), before);
    // Y cerrarla sin tocar nada, menos todavía: ni la pide. Solo se leen las
    // cuentas, para los recibos.
    final reads = finance.reads;
    await tester.tap(find.text('Categoría 37'));
    await tester.pumpAndSettle();
    await back(tester);
    expect(offset(), before);
    expect(finance.reads, reads + 1);
  });

  testWidgets('searching a category does not flicker on each letter', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.text('Categorías'));
    await tester.pumpAndSettle();
    final fades = find.ancestor(
      of: find.text('Categoría 12'),
      matching: find.byType(FadeTransition),
    );
    await tester.tap(find.byTooltip('Buscar categoría'));
    await tester.pumpAndSettle();
    for (final text in ['C', 'Categoría 1', 'Categoría 12']) {
      await tester.enterText(find.byType(TextField), text);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        for (final fade in tester.widgetList<FadeTransition>(fades)) {
          expect(fade.opacity.value, 1, reason: '«$text», cuadro $i');
        }
      }
    }
    // «Categoría 12» también es lo escrito en el buscador.
    expect(find.text('Categoría 13'), findsNothing);
  });

  testWidgets('a movement in Cuentas opens its receipt, with its actions', (
    tester,
  ) async {
    await render(tester, size: const Size(390, 1200));
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Almuerzo'));
    await tester.pumpAndSettle();
    expect(find.text('Repetir'), findsOneWidget);
    expect(find.text('Corregir'), findsOneWidget);
    final figures = statistics.requests.length;
    await tester.tap(find.text('Anular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anular').last);
    await tester.pumpAndSettle();
    expect(movements.cancellations, 1);
    // Deshacer sigue sirviendo después de salir de Cuentas.
    await back(tester);
    await back(tester);
    expect(find.byType(MoreScreen), findsOneWidget);
    await visitTabs(tester);
    final cancelled = statistics.requests.length;
    expect(cancelled, greaterThan(figures));
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(movements.restores, 1);
    // Las cifras del resto de la app también cuentan con eso.
    await visitTabs(tester);
    expect(statistics.requests.length, greaterThan(cancelled));
  });

  testWidgets('archiving from Cuentas reaches the rest of the app', (
    tester,
  ) async {
    await render(tester, size: const Size(390, 1200));
    final figures = statistics.requests.length;
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Archivar cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Archivar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Cuenta archivada.'), findsOneWidget);
    // La lista de detrás ya lo sabe al volver, y se puede deshacer desde allí.
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('1 archivada, aún suma L 25.00'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(finance.accountRows.single.archived, isFalse);
    expect(find.textContaining('archivada'), findsNothing);
    await back(tester);
    await visitTabs(tester);
    expect(statistics.requests.length, greaterThan(figures));
  });

  testWidgets('registering from an account updates the list behind it', (
    tester,
  ) async {
    await render(tester, size: const Size(390, 1200));
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    // Mientras tanto el saldo cambió en el servidor.
    final old = finance.accountRows.removeLast();
    finance.accountRows.add(
      Account(
        id: old.id,
        name: old.name,
        currency: old.currency,
        balance: BigInt.from(1000),
        included: true,
        archived: false,
        kind: old.kind,
      ),
    );
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await back(tester);
    expect(find.text('L 10.00'), findsWidgets);
    expect(find.text('L 25.00'), findsNothing);
  });
}
