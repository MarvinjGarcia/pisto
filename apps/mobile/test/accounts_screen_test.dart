import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/accounts/account_classifier.dart';
import 'package:money_manager/features/accounts/account_detail_screen.dart';
import 'package:money_manager/features/accounts/account_mini_card.dart';
import 'package:money_manager/features/accounts/accounts_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'catalog_test.dart' show CatalogFake, viewer, workspace;
import 'more_screen_test.dart' show loadFonts;

import 'package:money_manager/core/motion/staggered_entry.dart';

const _offline = ApiException('Sin conexión.', status: 503);

class _Finance extends CatalogFake {
  Object? failLoad, failArchive;
  int loads = 0;

  @override
  Future<List<Account>> accounts(String workspaceId) async {
    loads++;
    if (failLoad case final error?) throw error;
    return super.accounts(workspaceId);
  }

  @override
  Future<Account> archiveAccount(String workspaceId, String id, bool archived) {
    if (failArchive case final error?) throw error;
    return super.archiveAccount(workspaceId, id, archived);
  }
}

Account _account(
  String id,
  String name,
  int balance, {
  String currency = 'HNL',
  String kind = 'bank',
  bool included = true,
  bool archived = false,
}) => Account(
  id: id,
  name: name,
  currency: currency,
  balance: BigInt.from(balance),
  included: included,
  archived: archived,
  kind: kind,
);

List<Account> _accounts() => [
  _account('bac', 'BAC ahorro 0045821', 1845000),
  _account('cash', 'Efectivo', 125000, kind: 'cash'),
  _account('elga', 'Cooperativa Elga', 3210050, kind: 'cooperative'),
  _account('visa', 'Visa Ficohsa', -764000, kind: 'credit'),
  _account('usd', 'Ahorro en dólares', 42000, currency: 'USD'),
  _account('house', 'Fondo de la casa', 980000, included: false),
  _account('old', 'Cuenta vieja', 30000, archived: true),
];

void main() {
  late _Finance finance;
  late PrivacyController privacy;
  late MemoryUsageStore usage;
  var changes = 0;

  setUp(() {
    finance = _Finance()..accountRows.addAll(_accounts());
    privacy = PrivacyController();
    usage = MemoryUsageStore();
    changes = 0;
  });

  Future<void> render(
    WidgetTester tester, {
    Workspace space = workspace,
    Size size = const Size(390, 1200),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: PrivacyScope(controller: privacy, child: child!),
        ),
        home: Scaffold(
          body: AccountsScreen(
            repository: finance,
            workspace: space,
            usage: usage,
            onChanged: () => changes++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the list arrives part by part the first time, and only then', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Finder parts() => find.descendant(
      of: find.byType(AccountsScreen),
      matching: find.byType(StaggeredEntry),
    );
    // Lo que entra animado lleva su fundido; lo que no, va tal cual.
    Finder moving() =>
        find.descendant(of: parts(), matching: find.byType(Opacity));
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: PrivacyScope(
          controller: privacy,
          child: Scaffold(
            body: AccountsScreen(
              repository: finance,
              workspace: workspace,
              usage: usage,
            ),
          ),
        ),
      ),
    );
    // Mientras carga, nada se anima: es el esqueleto.
    expect(parts(), findsWidgets);
    expect(moving(), findsNothing);
    await tester.pump();
    await tester.pump();
    expect(find.text('Efectivo'), findsOneWidget);
    final arriving = tester.widgetList<StaggeredEntry>(parts()).toList();
    expect(arriving.length, greaterThan(2));
    expect(
      [for (final part in arriving) part.index],
      [for (var i = 0; i < arriving.length; i++) i],
    );
    double shown(int index) => tester
        .widget<Opacity>(
          find
              .descendant(of: parts().at(index), matching: find.byType(Opacity))
              .first,
        )
        .opacity;
    // De camino: la primera va por delante de la última.
    await tester.pump(const Duration(milliseconds: 120));
    expect(shown(0), greaterThan(shown(arriving.length - 1)));
    await tester.pumpAndSettle();
    expect(shown(arriving.length - 1), 1);

    // Recargar no las vuelve a montar ni a animar.
    final row = tester.state(
      find.ancestor(
        of: find.text('Efectivo'),
        matching: find.byType(StaggeredEntry),
      ),
    );
    await tester.drag(find.text('Efectivo'), const Offset(0, 400));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations || finance.loads > 1, isTrue);
    await tester.pumpAndSettle();
    expect(finance.loads, greaterThan(1));
    expect(
      tester.state(
        find.ancestor(
          of: find.text('Efectivo'),
          matching: find.byType(StaggeredEntry),
        ),
      ),
      same(row),
    );
    expect(shown(0), 1);
  });

  testWidgets('with reduced motion the list is simply there', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: PrivacyScope(
          controller: privacy,
          child: Scaffold(
            body: AccountsScreen(
              repository: finance,
              workspace: workspace,
              usage: usage,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Efectivo'), findsOneWidget);
    expect(
      tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('Efectivo'),
              matching: find.byType(FadeTransition),
            ),
          )
          .every((fade) => fade.opacity.value == 1),
      isTrue,
    );
  });

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  Future<void> archive(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, 'Archivar cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Archivar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('every account is on screen, under what they add up to', (
    tester,
  ) async {
    await render(tester);
    // 18,450 + 1,250 + 32,100.50 − 7,640 y 300 de la archivada.
    expect(find.textContaining('44,460'), findsOneWidget);
    expect(find.text('Tienes L 52,100.50 · '), findsOneWidget);
    expect(find.text('Debes L 7,640.00'), findsOneWidget);
    expect(find.text(r'Además, $420.00'), findsOneWidget);
    expect(find.byType(AccountThumb), findsNWidgets(6));
    expect(top(tester, 'Suman a tu total'), lessThan(top(tester, 'Efectivo')));
    expect(
      top(tester, 'Aparte de tu total'),
      greaterThan(top(tester, 'Ahorro en dólares')),
    );
    expect(
      top(tester, 'Fondo de la casa'),
      greaterThan(top(tester, 'Aparte de tu total')),
    );
    // Una deuda se dice, no se escribe con un signo.
    expect(find.text('Debes'), findsOneWidget);
    expect(find.text('L 7,640.00'), findsOneWidget);
  });

  testWidgets('hidden balances give away neither figures nor debts', (
    tester,
  ) async {
    privacy.setHideTotals(true);
    await render(tester);
    expect(find.textContaining('Debes'), findsNothing);
    expect(find.textContaining('Además'), findsNothing);
    expect(find.textContaining('44,460'), findsNothing);
    expect(find.text('1 archivada, aún suma ••••'), findsOneWidget);
  });

  testWidgets('archived accounts are one line that opens, and so do they', (
    tester,
  ) async {
    await render(tester);
    expect(find.text('Cuenta vieja'), findsNothing);
    await tester.tap(find.text('1 archivada, aún suma L 300.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuenta vieja'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountDetailScreen), findsOneWidget);
    await tester.tap(find.text('Restaurar cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Cuenta restaurada.'), findsOneWidget);
    expect(changes, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Cuenta vieja'), findsOneWidget);
    expect(find.textContaining('archivada'), findsNothing);
  });

  testWidgets('without archived accounts there is no line about them', (
    tester,
  ) async {
    finance.accountRows.removeWhere((a) => a.archived);
    await render(tester);
    expect(find.textContaining('rchivada'), findsNothing);
  });

  testWidgets('with everything archived, they are in sight', (tester) async {
    finance.accountRows.removeWhere((a) => !a.archived);
    await render(tester);
    expect(find.textContaining('No tienes cuentas abiertas'), findsOneWidget);
    expect(find.text('Cuenta vieja'), findsOneWidget);
  });

  testWidgets('archiving says the balance still counts and can be undone', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Archivar cuenta'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Su saldo de L 1,250.00 seguirá contando en tu total',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(finance.archives, 0);
    await archive(tester);
    expect(find.text('Cuenta archivada.'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(finance.accountRows.where((a) => a.archived).single.id, 'old');
    expect(find.text('Archivada'), findsNothing);
  });

  testWidgets('the undo notice goes away by itself', (tester) async {
    await render(tester);
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    await archive(tester);
    expect(find.text('Deshacer'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Deshacer'), findsNothing);
  });

  testWidgets('with nothing in it, or apart, archiving keeps quiet about it', (
    tester,
  ) async {
    await render(tester);
    await tester.tap(find.text('Fondo de la casa'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Archivar cuenta'));
    await tester.pumpAndSettle();
    expect(find.textContaining('seguirá contando'), findsNothing);
    expect(find.textContaining('Se conserva su historial'), findsOneWidget);
  });

  testWidgets('a failed archive or refresh leaves every account in place', (
    tester,
  ) async {
    await render(tester);
    finance.failArchive = _offline;
    await tester.tap(find.text('Efectivo').first);
    await tester.pumpAndSettle();
    await archive(tester);
    expect(find.text('Sin conexión.'), findsOneWidget);
    expect(find.text('Archivada'), findsNothing);
    expect(find.text('Editar'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    finance.failLoad = StateError('private detail');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 500));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(AccountThumb), findsNWidgets(6));
    expect(find.textContaining('No pudimos completar'), findsOneWidget);
    expect(find.textContaining('private detail'), findsNothing);
  });

  testWidgets('the first load failing offers to try again', (tester) async {
    finance.failLoad = _offline;
    await render(tester);
    expect(find.text('Sin conexión.'), findsOneWidget);
    finance.failLoad = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountThumb), findsNWidgets(6));
  });

  testWidgets('a reader sees the accounts and changes nothing', (tester) async {
    await render(tester, space: viewer);
    expect(find.text('Personal · Solo lectura'), findsOneWidget);
    await tester.tap(find.text('1 archivada, aún suma L 300.00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuenta vieja'));
    await tester.pumpAndSettle();
    expect(find.text('Archivada'), findsOneWidget);
    expect(find.text('Restaurar cuenta'), findsNothing);
  });

  group('«Otra» on purpose', () {
    setUp(() {
      finance.accountRows
        ..clear()
        ..add(_account('coins', 'Monedas antiguas', 1000, kind: 'other'));
    });

    testWidgets('is not asked about again', (tester) async {
      await render(tester);
      await tester.tap(find.text('1 cuenta sin tipo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dejarla como «Otra»'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountClassifierScreen), findsNothing);
      expect(find.textContaining('sin tipo'), findsNothing);
      expect(finance.writes, isEmpty);
      // Ni al volver a entrar.
      await tester.pumpWidget(const SizedBox());
      await render(tester);
      expect(find.textContaining('sin tipo'), findsNothing);
    });

    testWidgets('looking and leaving changes nothing', (tester) async {
      await render(tester);
      await tester.tap(find.text('1 cuenta sin tipo'));
      await tester.pumpAndSettle();
      final loads = finance.loads;
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(finance.loads, loads);
      expect(changes, 0);
      expect(find.text('1 cuenta sin tipo'), findsOneWidget);
    });

    testWidgets('choosing it in the form counts too', (tester) async {
      await render(tester);
      await tester.tap(find.byTooltip('Nueva cuenta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Sobre');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Otra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Sobre'), findsOneWidget);
      expect(find.text('1 cuenta sin tipo'), findsOneWidget);
    });
  });

  testWidgets('nothing is cut off with large text or on a narrow phone', (
    tester,
  ) async {
    // Con las letras de verdad: las de las pruebas son mucho más anchas.
    await tester.runAsync(loadFonts);
    for (final (width, scale) in [(320.0, 1.0), (390.0, 2.0)]) {
      await render(tester, size: Size(width, 3000), scale: scale);
      for (final element in find.byType(RichText).evaluate()) {
        final text = element.renderObject! as RenderParagraph;
        expect(
          text.didExceedMaxLines,
          isFalse,
          reason: '${text.text.toPlainText()} a $width ×$scale',
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
