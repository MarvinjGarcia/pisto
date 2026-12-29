import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide fail;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/accounts/account_form.dart';
import 'package:money_manager/features/accounts/account_front_card.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/home/home_wallet.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/movements/movements_screen.dart';
import 'package:money_manager/features/movements/quick_add_sheet.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
// La versión en memoria del mismo almacén; llega con `shared_preferences`.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'amount_helpers.dart';
import 'home_test.dart' show HomeFinance, account, owner;
import 'movements_test.dart' as fixtures show categories;
import 'movements_test.dart' show FakeMovements, record;
import 'statistics_test.dart' show FakeStatistics;
import 'widget_test.dart' show FakeAuth;

const _viewer = Workspace(
  id: 'one',
  name: 'Personal',
  currency: 'HNL',
  role: 'viewer',
);

/// Siete cuentas como las de verdad: tres suman, una no, una es de otra moneda y
/// dos son tarjetas de crédito; aparte, dos archivadas (una aún con saldo).
List<Account> _accounts({int visa = -230000}) => [
  account('cash', 'Efectivo', 'HNL', 10000, kind: 'cash'),
  account('bank', 'Banco', 'HNL', 250000, kind: 'bank'),
  account('save', 'Ahorro', 'HNL', 90000, kind: 'bank'),
  account('visa', 'Visa', 'HNL', visa, included: false, kind: 'credit'),
  account('apart', 'Fondo aparte', 'HNL', 999900, included: false),
  account('usd', 'Dólares', 'USD', 120000),
  account('old', 'Cuenta vieja', 'HNL', 5000, archived: true),
  account('empty', 'Vacía', 'HNL', 0, archived: true),
];

class _Finance extends HomeFinance {
  _Finance([List<Account>? custom]) : super(custom ?? _accounts());
  @override
  Future<List<Category>> categories(String id) async => fixtures.categories;
}

/// Movimientos de cada cuenta: los últimos y lo que entró y salió en el mes.
class _Movements extends FakeMovements {
  int total = 26;
  bool failMonth = false;
  final flows = <String, (int, int)>{};

  List<Map<String, String>> get months =>
      filters.where((f) => f['limit'] == '1').toList();

  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async {
    filters.add(Map.of(query));
    final month = query['limit'] == '1';
    if (month && failMonth) throw Exception('Unavailable');
    final flow = flows[query['accountId']] ?? (0, 0);
    final cancelled = cancellations > restores;
    return MovementPage({
      'items': cancelled ? <Object>[] : [record()],
      'total': cancelled ? total - 1 : total,
      'summary': [
        if (month && flow != (0, 0))
          {
            'currency': 'HNL',
            'income_minor': '${flow.$1}',
            'expense_minor': '${flow.$2}',
          },
      ],
    });
  }
}

void main() {
  late MemoryUsageStore usage;
  late PrivacyController privacy;
  late _Movements movements;
  final transfers = <(String, String?)>[], opened = <String>[];
  var changes = 0, news = 0, accountsOpened = 0, all = 0;

  setUpAll(() async {
    // La letra y los iconos de verdad: si algo cabe o no depende de ellos.
    final manifest = json.decode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<dynamic>;
    for (final family in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(family['family'] as String);
      for (final font in (family['fonts'] as List).cast<Map>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });

  setUp(() {
    usage = MemoryUsageStore();
    privacy = PrivacyController(usage);
    movements = _Movements();
    transfers.clear();
    opened.clear();
    changes = news = accountsOpened = all = 0;
  });

  Future<void> render(
    WidgetTester tester, {
    List<Account>? accounts,
    Workspace workspace = owner,
    Size size = const Size(400, 2600),
    double scale = 1,
    bool still = false,
    Brightness brightness = Brightness.light,
    String key = 'home',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: still,
          ),
          child: PrivacyScope(controller: privacy, child: child!),
        ),
        home: Scaffold(
          body: HomeScreen(
            key: ValueKey(key),
            workspace: workspace,
            finance: _Finance(accounts),
            statistics: FakeStatistics(),
            movements: movements,
            usage: usage,
            onOpenMovements: () => all++,
            onOpenAccounts: () => accountsOpened++,
            onOpenAccount: (_) => opened.add('detail'),
            onOpenAccountMovements: (a) => opened.add(a.id),
            onTransfer: (from, to) => transfers.add((from.id, to?.id)),
            onNewAccount: () => news++,
            onDataChanged: () => changes++,
            clock: () => DateTime(2026, 10, 10, 15),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder front(String id) => find.byKey(homeWalletFrontKey(id));

  Future<void> openDeck(WidgetTester tester) async {
    await tester.tap(find.byIcon(LucideIcons.chevronsUpDown));
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  group('what a card says', () {
    test(
      'a credit card in the red is owed, and out of the total it says so',
      () {
        ({String label, BigInt amount}) of(
          int balance, {
          String kind = 'bank',
          bool included = true,
          bool hidden = false,
        }) => accountBalance(
          account('a', 'A', 'HNL', balance, kind: kind, included: included),
          hidden: hidden,
        );
        expect(of(500), (label: 'Saldo disponible', amount: BigInt.from(500)));
        expect(of(500, included: false).label, 'Saldo, aparte de tu total');
        expect(of(-500, kind: 'credit'), (
          label: 'Debes',
          amount: BigInt.from(500),
        ));
        expect(
          of(-500, kind: 'credit', included: false).label,
          'Debes, aparte de tu total',
        );
        // A favor en la tarjeta, o en rojo en el banco: no es una deuda de tarjeta.
        expect(of(500, kind: 'credit').label, 'Saldo disponible');
        expect(of(-500), (
          label: 'Saldo disponible',
          amount: BigInt.from(-500),
        ));
        // Con los saldos ocultos no se cuenta que hay una deuda.
        expect(
          of(-500, kind: 'credit', hidden: true).label,
          'Saldo disponible',
        );
      },
    );

    testWidgets('its place in the deck and what moved this month', (
      tester,
    ) async {
      movements.flows['bank'] = (3000000, 1250);
      await render(tester);
      expect(find.text('2 de 6'), findsOneWidget);
      expect(find.text('Entró en oct.'), findsOneWidget);
      expect(find.text('L 30,000.00'), findsOneWidget);
      expect(find.text('Salió'), findsOneWidget);
      expect(find.text('L 12.50'), findsOneWidget);
      // Solo esta cuenta, desde el día 1.
      expect(movements.months.single['accountId'], 'bank');
      expect(
        movements.months.single['from'],
        DateTime(2026, 10).toUtc().toIso8601String(),
      );
      // La moneda del espacio no se repite en la esquina.
      expect(
        find.descendant(of: front('bank'), matching: find.text('HNL')),
        findsNothing,
      );
    });

    testWidgets('what is zero is not said', (tester) async {
      movements.flows['bank'] = (0, 1250);
      await render(tester);
      expect(find.textContaining('Entró'), findsNothing);
      expect(find.text('Salió en oct.'), findsOneWidget);
      await tester.tap(find.text('Ahorro'));
      await tester.pumpAndSettle();
      expect(find.text('Sin gastos ni ingresos en oct.'), findsOneWidget);
      expect(find.text('Salió en oct.'), findsNothing);
      // Al volver a una que ya se vio no se pide de nuevo.
      final asked = movements.months.length;
      await tester.drag(front('save'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(front('bank'), findsOneWidget);
      expect(find.text('Salió en oct.'), findsOneWidget);
      expect(movements.months.length, asked);
    });

    testWidgets('a month that does not load is simply not there', (
      tester,
    ) async {
      movements
        ..flows['bank'] = (0, 1250)
        ..failMonth = true;
      await render(tester);
      expect(front('bank'), findsOneWidget);
      expect(find.textContaining('oct.'), findsNothing);
      expect(find.text('Transferir'), findsOneWidget);
    });

    testWidgets('after a change it never keeps the figure of before', (
      tester,
    ) async {
      movements.flows['bank'] = (0, 1250);
      await render(tester);
      expect(find.text('L 12.50'), findsOneWidget);
      // Se anula un movimiento y, al recargar, el mes no llega.
      movements.failMonth = true;
      await tester.tap(find.text('Almuerzo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anular'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Anular'));
      await tester.pumpAndSettle();
      expect(find.text('Salió en oct.'), findsNothing);
    });

    testWidgets('either way of hiding covers what moved', (tester) async {
      movements.flows['bank'] = (3000000, 1250);
      await render(tester);
      for (final hide in [privacy.setHideTotals, privacy.setHideAmounts]) {
        hide(true);
        await tester.pumpAndSettle();
        expect(find.textContaining('30,000'), findsNothing);
        expect(find.text('L 12.50'), findsNothing);
        hide(false);
        await tester.pumpAndSettle();
        expect(find.text('L 12.50'), findsOneWidget);
      }
    });
  });

  group('the front card', () {
    testWidgets('is the one used last, not the richest', (tester) async {
      await usage.saveFrontAccount('one', 'cash');
      await render(tester);
      expect(front('cash'), findsOneWidget);
      // La que se trae al frente es la que espera la próxima vez.
      await tester.tap(find.text('Ahorro'));
      await tester.pumpAndSettle();
      expect(await usage.frontAccount('one'), 'save');
      await render(tester, key: 'again');
      expect(front('save'), findsOneWidget);
    });

    testWidgets('falls back to the richest that counts in the total', (
      tester,
    ) async {
      // La última que se usó ya está archivada.
      await usage.saveFrontAccount('one', 'old');
      await render(tester);
      expect(front('bank'), findsOneWidget);
    });

    test('without any account that counts, the richest there is', () {
      String? pick(List<Account> accounts) =>
          defaultWalletAccount(accounts, 'HNL');
      expect(pick(_accounts()), 'bank');
      expect(
        pick(_accounts().where((a) => !a.included || a.id == 'usd').toList()),
        'apart',
      );
      expect(pick([account('usd', 'Dólares', 'USD', 1)]), 'usd');
      expect(pick([account('old', 'Vieja', 'HNL', 1, archived: true)]), isNull);
    });

    test(
      'registering something also brings that account to the front',
      () async {
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        for (final store in [MemoryUsageStore(), PrefsUsageStore()]) {
          expect(await store.frontAccount('one'), isNull);
          await store.saveLastAccount('one', 'bank');
          expect(await store.frontAccount('one'), 'bank');
          await store.saveFrontAccount('one', 'cash');
          expect(await store.frontAccount('one'), 'cash');
          expect(await store.lastAccount('one'), 'bank');
          expect(await store.frontAccount('two'), isNull);
        }
        // Quien ya usaba la app solo tiene guardada la última con la que registró.
        await SharedPreferencesAsync().remove('pisto.frontAccount.one');
        expect(await PrefsUsageStore().frontAccount('one'), 'bank');
      },
    );
  });

  group('its shortcut', () {
    testWidgets('transfers from an account', (tester) async {
      await render(tester);
      await tester.tap(find.text('Transferir'));
      await tester.pumpAndSettle();
      expect(transfers, [('bank', null)]);
    });

    testWidgets('pays a credit card with the account used last', (
      tester,
    ) async {
      await usage.saveLastAccount('one', 'cash');
      await usage.saveFrontAccount('one', 'visa');
      movements.flows['visa'] = (0, 48000);
      await render(tester);
      expect(find.text('Debes, aparte de tu total'), findsOneWidget);
      expect(find.text('L 2,300.00'), findsOneWidget);
      expect(find.text('Compraste en oct.'), findsOneWidget);
      await tester.tap(find.text('Pagar'));
      await tester.pumpAndSettle();
      expect(transfers, [('cash', 'visa')]);
    });

    testWidgets('a card with nothing owed is not paid', (tester) async {
      await usage.saveFrontAccount('one', 'visa');
      await render(tester, accounts: _accounts(visa: 0));
      expect(find.text('Pagar'), findsNothing);
      expect(find.text('Transferir'), findsOneWidget);
      // Oculto, no se nota la diferencia.
      privacy.setHideTotals(true);
      await tester.pumpAndSettle();
      expect(find.text('Pagar'), findsOneWidget);
    });

    test('the card is paid from an account that can', () {
      final accounts = _accounts();
      final visa = accounts.firstWhere((a) => a.id == 'visa');
      String? from(List<Account> accounts, [String? last]) =>
          payingAccount(accounts, visa, last: last)?.id;
      expect(from(accounts, 'cash'), 'cash');
      // Ni la propia tarjeta, ni otra moneda, ni una archivada.
      for (final last in [null, 'visa', 'usd', 'old', 'gone']) {
        expect(from(accounts, last), 'bank', reason: '$last');
      }
      // Antes otra tarjeta que nada; sin ninguna, no se ofrece.
      final other = account('mc', 'Master', 'HNL', -100, kind: 'credit');
      expect(from([visa, other]), 'mc');
      expect(from([visa, account('usd', 'Dólares', 'USD', 1)]), isNull);
    });

    testWidgets('is not offered without another account, or to a reader', (
      tester,
    ) async {
      await usage.saveFrontAccount('one', 'usd');
      await render(tester);
      expect(front('usd'), findsOneWidget);
      expect(find.text('Transferir'), findsNothing);
      await usage.saveFrontAccount('one', 'bank');
      await render(tester, workspace: _viewer, key: 'viewer');
      expect(front('bank'), findsOneWidget);
      expect(find.text('Transferir'), findsNothing);
    });
  });

  group('the open deck', () {
    testWidgets('shows every account and why the total is what it is', (
      tester,
    ) async {
      await render(tester);
      // Cerrado caben cuatro.
      expect(find.text('Visa'), findsOneWidget);
      expect(find.text('Dólares'), findsNothing);
      await openDeck(tester);
      for (final name in [
        'Efectivo',
        'Banco',
        'Ahorro',
        'Visa',
        'Fondo aparte',
        'Dólares',
      ]) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.text('Suman a tu total · 3'), findsOneWidget);
      expect(find.text('Aparte, no suman · 3'), findsOneWidget);
      final apart = top(tester, 'Aparte, no suman · 3');
      for (final name in ['Efectivo', 'Banco', 'Ahorro']) {
        expect(top(tester, name), lessThan(apart), reason: name);
      }
      for (final name in ['Visa', 'Fondo aparte', 'Dólares']) {
        expect(top(tester, name), greaterThan(apart), reason: name);
      }
      // 100 + 2,500 + 900 + 50 de una archivada: justo el total de arriba. La
      // archivada sin saldo no pinta nada.
      expect(find.text('L 3,550.00'), findsOneWidget);
      expect(find.text('1 archivada que aún suma'), findsOneWidget);
      expect(find.text('L 50.00'), findsOneWidget);
      expect(top(tester, '1 archivada que aún suma'), lessThan(apart));
      await tester.tap(find.text('1 archivada que aún suma'));
      expect(accountsOpened, 1);
      // Sin una delante no hay movimientos de los que hablar.
      expect(find.text('Últimos movimientos'), findsNothing);
      expect(front('bank'), findsNothing);
      await tester.tap(find.text('Nueva cuenta'));
      expect(news, 1);
    });

    testWidgets('the groups follow the currency of the total', (tester) async {
      await render(tester);
      await tester.tap(find.byTooltip('Cambiar moneda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('USD').last);
      await tester.pumpAndSettle();
      await openDeck(tester);
      expect(find.text('Suman a tu total · 1'), findsOneWidget);
      expect(find.text('Aparte, no suman · 5'), findsOneWidget);
      expect(
        top(tester, 'Dólares'),
        lessThan(top(tester, 'Aparte, no suman · 5')),
      );
      // La archivada es en lempiras: a este total no suma.
      expect(find.textContaining('archivada'), findsNothing);
    });

    testWidgets('picking a card leaves it in front and closes', (tester) async {
      await render(tester);
      await openDeck(tester);
      // La que iba delante está marcada.
      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      await tester.tap(find.text('Dólares'));
      await tester.pumpAndSettle();
      expect(front('usd'), findsOneWidget);
      expect(find.text('6 de 6'), findsOneWidget);
      expect(find.text('Aparte, no suman · 3'), findsNothing);
      expect(find.text('Últimos movimientos'), findsOneWidget);
      expect(await usage.frontAccount('one'), 'usd');
    });

    testWidgets('«Cerrar» puts the same card back', (tester) async {
      await render(tester);
      final rest = tester.getRect(front('bank'));
      await openDeck(tester);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(tester.getRect(front('bank')), rest);
      expect(find.text('Dólares'), findsNothing);
    });

    testWidgets('the system back closes it before leaving', (tester) async {
      await render(tester);
      await openDeck(tester);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(front('bank'), findsOneWidget);
    });

    testWidgets('the cards travel between the deck and the list', (
      tester,
    ) async {
      await render(tester);
      final closed = top(tester, 'Ahorro');
      await tester.tap(find.byIcon(LucideIcons.chevronsUpDown));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final going = top(tester, 'Ahorro');
      // Las que no se veían llegan con un fundido.
      expect(find.text('Dólares'), findsOneWidget);
      await tester.pumpAndSettle();
      final open = top(tester, 'Ahorro');
      expect(going, isNot(closeTo(closed, 1)));
      expect(going, isNot(closeTo(open, 1)));
      // Al cerrar, las que no caben suben a meterse detrás antes de irse.
      final usd = top(tester, 'Dólares');
      await tester.tap(find.text('Cerrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(top(tester, 'Dólares'), lessThan(usd));
      await tester.pumpAndSettle();
      expect(find.text('Dólares'), findsNothing);
      expect(top(tester, 'Ahorro'), closed);
    });

    testWidgets('with reduced motion it is open at once', (tester) async {
      await render(tester, still: true);
      await tester.tap(find.byIcon(LucideIcons.chevronsUpDown));
      await tester.pump();
      await tester.pump();
      final open = top(tester, 'Dólares');
      await tester.pumpAndSettle();
      expect(top(tester, 'Dólares'), open);
      await tester.tap(find.text('Cerrar'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Dólares'), findsNothing);
      expect(front('bank'), findsOneWidget);
    });

    testWidgets('a reader sees them all but cannot add one', (tester) async {
      await render(tester, workspace: _viewer);
      await openDeck(tester);
      expect(find.text('Suman a tu total · 3'), findsOneWidget);
      expect(find.text('Nueva cuenta'), findsNothing);
    });

    testWidgets('with a single account there is nothing to open', (
      tester,
    ) async {
      await render(tester, accounts: [account('cash', 'Efectivo', 'HNL', 1)]);
      expect(find.byIcon(LucideIcons.chevronsUpDown), findsNothing);
      expect(find.text('1 de 1'), findsNothing);
    });
  });

  group('the latest movements', () {
    testWidgets('«Ver los 1,324» are those of the front account', (
      tester,
    ) async {
      movements.total = 1324;
      await render(tester);
      await tester.tap(find.text('Ver los 1,324'));
      expect(opened, ['bank']);
      expect(all, 0);
    });

    testWidgets('with a single account they are all of them', (tester) async {
      await render(tester, accounts: [account('cash', 'Efectivo', 'HNL', 1)]);
      await tester.tap(find.text('Ver los 26'));
      expect(all, 1);
      expect(opened, isEmpty);
    });

    testWidgets('three or fewer are already in sight', (tester) async {
      movements.total = 3;
      await render(tester);
      expect(find.text('Últimos movimientos'), findsOneWidget);
      expect(find.textContaining('Ver los'), findsNothing);
    });

    testWidgets('a row opens its receipt, and cancelling can be undone', (
      tester,
    ) async {
      await render(tester);
      await tester.tap(find.text('Almuerzo'));
      await tester.pumpAndSettle();
      expect(find.text('Corregir'), findsOneWidget);
      expect(opened, isEmpty);
      await tester.tap(find.text('Anular'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Anular'));
      await tester.pumpAndSettle();
      expect(movements.cancellations, 1);
      expect(changes, 1);
      expect(find.text('Almuerzo'), findsNothing);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(movements.restores, 1);
      expect(changes, 2);
      expect(find.text('Almuerzo'), findsOneWidget);
    });

    testWidgets('a row can be corrected from here', (tester) async {
      await render(tester);
      await tester.tap(find.text('Almuerzo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Corregir'));
      await tester.pumpAndSettle();
      final sheet = tester.widget<QuickAddSheet>(find.byType(QuickAddSheet));
      expect(sheet.movement?.id, 'movement');
    });

    testWidgets('a reader opens the receipt but changes nothing', (
      tester,
    ) async {
      await render(tester, workspace: _viewer);
      await tester.tap(find.text('Almuerzo'));
      await tester.pumpAndSettle();
      expect(find.text('Corregir'), findsNothing);
      expect(find.text('Anular'), findsNothing);
    });
  });

  group('for everyone', () {
    testWidgets('the card, its counter and its shortcut are read apart', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      movements.flows['bank'] = (0, 1250);
      await render(tester);
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Banco, saldo disponible, L 2,500\.00$'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Cuenta 2 de 6. Ver todas las cuentas'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Transferir'), findsOneWidget);
      expect(find.bySemanticsLabel('Salió en oct. L 12.50'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Ver los 26 movimientos de Banco'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('the open deck is read from top to bottom', (tester) async {
      final handle = tester.ensureSemantics();
      await render(tester);
      await openDeck(tester);
      final read = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label.split(',').first.split(' · ').first,
      ];
      final from = read.indexOf('Suman a tu total');
      expect(read.skip(from).take(12), [
        'Suman a tu total',
        'Cerrar',
        'Efectivo',
        'Banco',
        'Ahorro',
        '1 archivada que aún suma\nL 50.00',
        'Aparte',
        'Visa',
        'Fondo aparte',
        'Dólares',
        'Nueva cuenta',
      ]);
      handle.dispose();
    });

    testWidgets('everything in the wallet is easy to hit', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final all = _accounts();
      for (final open in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: pistoTheme(Brightness.light),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: HomeWallet(
                  accounts: all.where((a) => !a.archived).toList(),
                  selected: 'bank',
                  onSelected: (_) {},
                  onOpen: (_) {},
                  currency: 'HNL',
                  month: 'oct',
                  action: 'Transferir',
                  onAction: (_) {},
                  expanded: open,
                  onExpanded: (_) {},
                  archived: [all.firstWhere((a) => a.id == 'old')],
                  onOpenArchived: () {},
                  onNew: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final (label, guideline) in [
          ('48 × 48', androidTapTargetGuideline),
          ('con nombre', labeledTapTargetGuideline),
          ('contraste', textContrastGuideline),
        ]) {
          await expectLater(
            tester,
            meetsGuideline(guideline),
            reason: '$label, ${open ? 'abierto' : 'cerrado'}',
          );
        }
      }
      handle.dispose();
    });

    for (final width in [320.0, 360.0, 390.0, 412.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('fits $width wide with text ×$scale', (tester) async {
          final size = Size(width, 5200);
          movements.flows['visa'] = (1234567890, 1234567890);
          movements.flows['bank'] = (1234567890, 1234567890);
          final accounts = [
            for (final a in _accounts(visa: -1234567890))
              if (a.id == 'bank')
                account(
                  'bank',
                  'Cuenta de ahorro para la casa nueva',
                  'HNL',
                  1234567890,
                )
              else
                a,
          ];
          await render(tester, accounts: accounts, size: size, scale: scale);
          expect(tester.takeException(), isNull);
          await openDeck(tester);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Visa'));
          await tester.pumpAndSettle();
          expect(front('visa'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('in the app', () {
    late SessionController session;
    late ThemeController theme;
    late FakeAuth auth;

    Future<void> start(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      addTearDown(() async {
        session.dispose();
        theme.dispose();
        await auth.events.close();
      });
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: _Finance(),
          theme: theme,
          movements: movements,
          statistics: FakeStatistics(),
          usage: usage,
          clock: () => DateTime(2026, 10, 10, 9),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder tab(String label) => find.descendant(
      of: find.byType(PistoNavBar),
      matching: find.byTooltip(label),
    );
    QuickAddSheet sheet(WidgetTester tester) =>
        tester.widget(find.byType(QuickAddSheet));

    testWidgets('«+» registers with the card in front, only here', (
      tester,
    ) async {
      await usage.saveLastAccount('one', 'cash');
      await usage.saveFrontAccount('one', 'save');
      await start(tester);
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      expect(sheet(tester).account, 'save');
      await fillMovement(tester);
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(movements.saves.single['accountId'], 'save');
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      expect(sheet(tester).account, isNull);
    });

    testWidgets('paying the card is a transfer into it', (tester) async {
      await usage.saveLastAccount('one', 'cash');
      await usage.saveFrontAccount('one', 'visa');
      await start(tester);
      await tester.tap(find.text('Pagar'));
      await tester.pumpAndSettle();
      expect(sheet(tester).kind, 'transfer');
      await typeAmount(tester, '5');
      await tester.tap(find.text('Guardar transferencia'));
      await tester.pumpAndSettle();
      final saved = movements.saves.single;
      expect(saved['kind'], 'transfer');
      expect(saved['accountId'], 'cash');
      expect(saved['destinationAccountId'], 'visa');
    });

    testWidgets('«Ver los» filters the list, and new accounts start here', (
      tester,
    ) async {
      await start(tester);
      await tester.tap(find.text('Ver los 26'));
      await tester.pumpAndSettle();
      expect(movements.filters.last['accountId'], 'bank');
      expect(find.byType(MovementsScreen), findsOneWidget);
      await tester.tap(tab('Billetera'));
      await tester.pumpAndSettle();
      await openDeck(tester);
      final asked = movements.filters.length;
      await tester.tap(find.text('Nueva cuenta'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountForm), findsOneWidget);
      // Cerrarla sin tocar nada no vuelve a pedir nada.
      await tester.tap(find.byTooltip('Cerrar editor'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountForm), findsNothing);
      expect(movements.filters.length, asked);
    });

    testWidgets('back closes the deck without asking for anything again', (
      tester,
    ) async {
      await start(tester);
      await openDeck(tester);
      final asked = movements.filters.length;
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(front('bank'), findsOneWidget);
      expect(find.byType(AccountFrontCard), findsOneWidget);
      expect(movements.filters.length, asked);
    });

    testWidgets('cancelling from here refreshes the other tabs', (
      tester,
    ) async {
      await start(tester);
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Billetera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Almuerzo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anular'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Anular'));
      await tester.pumpAndSettle();
      final before = movements.filters.length;
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      expect(movements.filters.length, greaterThan(before));
      expect(find.text('Almuerzo'), findsNothing);
    });
  });
}
