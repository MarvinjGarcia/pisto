import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/features/accounts/account_mini_card.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import '../../test/amount_helpers.dart';
import '../../test/capture_helpers.dart';
import '../../test/movements_test.dart' show FakeMovements;
import '../../test/statistics_test.dart' show FakeStatistics, reportJson;
import '../../test/widget_test.dart' show FakeAuth, FakeFinance;

// Las pantallas del teléfono de la landing: la app de verdad, con los mismos
// datos inventados que la web (`apps/web/src/components/landing/sample.ts`),
// mientras se anota un café. No corre con las demás pruebas: la pide
// `tools/landing-phone.mjs`, que pasa las imágenes a WebP.

const _expenses = [
  ('market', 'Mercado', 'shopping-cart', '#d9622b'),
  ('coffee', 'Café', 'coffee', '#8a5a32'),
  ('taxi', 'Taxi', 'car-taxi-front', '#2b7c86'),
  ('fuel', 'Gasolina', 'fuel', '#8a5a9b'),
  ('home', 'Hogar', 'house', '#2f6fb3'),
  ('health', 'Salud', 'heart', '#c2456b'),
  ('internet', 'Internet', 'wifi', '#3c7a7a'),
  ('gifts', 'Regalos', 'gift', '#a9507f'),
  ('school', 'Escuela', 'graduation-cap', '#6366f1'),
  ('pets', 'Mascotas', 'paw-print', '#6c8e23'),
  ('film', 'Cine', 'film', '#5b6e86'),
  ('pizza', 'Pizza', 'pizza', '#8a6a1f'),
];

/// Lo que cambia al guardar el café.
class _Sample {
  int spent = 0;
}

class _Auth extends FakeAuth {
  _Auth() : super('user');
  @override
  String get email => 'ana@example.invalid';
}

class _Finance extends FakeFinance {
  _Finance(this.sample);
  final _Sample sample;
  @override
  Future<List<Workspace>> workspaces() async => const [
    Workspace(id: 'one', name: 'Personal', currency: 'HNL', role: 'owner'),
  ];
  @override
  Future<List<Account>> accounts(String id) async => [
    for (final (id, name, balance, kind, design) in [
      ('cash', 'Efectivo', 324000 - sample.spent, 'cash', 'topo'),
      ('bank', 'Banco', 2193550, 'bank', 'waves'),
      ('card', 'Tarjeta', -79500, 'credit', 'diagonal'),
    ])
      Account(
        id: id,
        name: name,
        currency: 'HNL',
        balance: BigInt.from(balance),
        included: true,
        archived: false,
        kind: kind,
        cardDesign: design,
      ),
  ];
  @override
  Future<List<Category>> categories(String id) async => [
    for (final (id, name, icon, color) in _expenses)
      Category(
        id: id,
        name: name,
        kind: 'expense',
        color: color,
        icon: icon,
        archived: false,
      ),
  ];
}

class _Movements extends FakeMovements {
  _Movements(this.sample);
  final _Sample sample;

  Map<String, dynamic> _row(
    String category,
    String note,
    int amount,
    int days,
  ) {
    final name = _expenses.firstWhere((c) => c.$1 == category).$2;
    return {
      'id': '$category-$days',
      'kind': 'expense',
      'category_id': category,
      'category_name': name,
      'occurred_at': DateTime.now()
          .subtract(Duration(days: days))
          .toUtc()
          .toIso8601String(),
      'note': note,
      'deleted_at': null,
      'entries': [
        {
          'account_id': 'cash',
          'account_name': 'Efectivo',
          'currency': 'HNL',
          'amount_minor': '-$amount',
        },
      ],
    };
  }

  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> query,
  ) async => MovementPage({
    'items': [
      if (sample.spent > 0) _row('coffee', '', sample.spent, 0),
      _row('market', 'Súper', 125000, 0),
      _row('taxi', 'Taxi al trabajo', 8000, 1),
      _row('fuel', 'Tanque lleno', 90000, 2),
    ],
    'total': 24,
    'summary': [
      {
        'currency': 'HNL',
        'income_minor': '0',
        'expense_minor': '${176000 + sample.spent}',
      },
    ],
  });

  @override
  Future<String?> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  }) {
    sample.spent = 4500;
    return super.saveMovement(workspace, data, id: id);
  }
}

class _Statistics extends FakeStatistics {
  _Statistics(this.sample);
  final _Sample sample;
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    final expense = 1810000 + sample.spent;
    return Statistics(
      reportJson(filters)
        ..['totals'] = [
          {
            'currency': 'HNL',
            'income': '2800000',
            'expense': '$expense',
            'net': '${2800000 - expense}',
            'count': 24,
          },
        ],
    );
  }
}

void main() {
  const canvas = ValueKey('landing-canvas');

  setUpAll(() async {
    for (final (family, file) in [
      ('Gabarito', 'assets/fonts/Gabarito-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
      (
        'packages/lucide_icons_flutter/Lucide',
        'packages/lucide_icons_flutter/assets/lucide.ttf',
      ),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(file))).load();
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('writes down a coffee in ${brightness.name}', (tester) async {
      // El tamaño de un Pixel, con su barra de estado y la de gestos.
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
      addTearDown(tester.view.reset);
      debugDisableShadows = false;

      final sample = _Sample();
      final usage = MemoryUsageStore();
      await usage.saveFrontAccount('one', 'cash');
      await usage.saveLastAccount('one', 'cash');
      await usage.saveTopCategories('one', [for (final c in _expenses) c.$1]);
      final auth = _Auth();
      final session = SessionController(auth);
      final theme = ThemeController(
        persist: false,
        season: ThemeController.seasonNone,
      );
      await theme.setMode(
        brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: canvas,
          child: MoneyManagerApp(
            session: session,
            repository: _Finance(sample),
            theme: theme,
            movements: _Movements(sample),
            statistics: _Statistics(sample),
            usage: usage,
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> capture(String name) => saveCapture(
        tester,
        find.byKey(canvas),
        '$name-${brightness.name}',
        pixelRatio: 2,
      );

      await capture('wallet');
      await tester.tap(find.byTooltip('Registrar movimiento'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(accountMiniCardKey('cash')));
      await tester.pumpAndSettle();
      await capture('entry');
      await typeAmount(tester, '45');
      await tester.tap(find.text('Café').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture('coffee');
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();
      expect(sample.spent, 4500);
      // Cuando ya se fue el aviso de «Deshacer», que tapa la lista.
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Deshacer'), findsNothing);
      await capture('saved');

      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      theme.dispose();
      await auth.events.close();
    });
  }
}
