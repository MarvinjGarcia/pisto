// UX audit harness: runs the real MoneyManagerApp with in-memory fake repositories.
// No Supabase, no network. Query params: ?in=1 (signed in), ?theme=dark.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/settings/settings_repository.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);

class AuditAccount {
  const AuditAccount(this.id, this.name, this.kind, this.currency, this.opening);
  final String id, name, kind, currency;
  final int opening;
}

class AuditData {
  AuditData() {
    _seed();
  }
  final categories = <Category>[];
  final accounts = const [
    AuditAccount('a-cash', 'Efectivo', 'cash', 'HNL', 350000),
    AuditAccount('a-bank', 'Banco Atlántida', 'bank', 'HNL', 4200000),
    AuditAccount('a-card', 'Tarjeta Visa', 'credit', 'HNL', 0),
    AuditAccount('a-usd', 'Ahorros USD', 'bank', 'USD', 120000),
  ];
  final movements = <Map<String, dynamic>>[];
  int _n = 1000;
  final _rand = Random(42);
  final _now = DateTime.now();

  Category _cat(String name) => categories.firstWhere((c) => c.name == name);
  AuditAccount _acc(String name) => accounts.firstWhere((a) => a.name == name);
  int _between(int min, int max) =>
      ((min + _rand.nextDouble() * (max - min)) / 100).round() * 100;

  void _add(
    String kind,
    DateTime date,
    Category? category,
    String note,
    List<(AuditAccount, int)> entries,
  ) {
    if (date.isAfter(_now)) return;
    movements.add({
      'id': 'm-${_n++}',
      'kind': kind,
      'category_id': category?.id,
      'category_name': category?.name,
      'occurred_at': date.toUtc().toIso8601String(),
      'note': note,
      'deleted_at': null,
      'entries': [
        for (final e in entries)
          {
            'account_id': e.$1.id,
            'account_name': e.$1.name,
            'currency': e.$1.currency,
            'amount_minor': '${e.$2}',
          },
      ],
    });
  }

  void _seed() {
    const specs = [
      ('Salario', 'income', 'briefcase-business', '#2f9e6b'),
      ('Freelance', 'income', 'banknote', '#0ea5a4'),
      ('Alimentación', 'expense', 'utensils', '#f97316'),
      ('Transporte', 'expense', 'car', '#3b82f6'),
      ('Hogar', 'expense', 'house', '#a16207'),
      ('Salud', 'expense', 'heart', '#e11d48'),
      ('Compras', 'expense', 'shopping-cart', '#8b5cf6'),
      ('Regalos', 'expense', 'gift', '#ec4899'),
    ];
    for (final (i, s) in specs.indexed) {
      categories.add(
        Category(
          id: 'c-$i',
          name: s.$1,
          kind: s.$2,
          color: s.$4,
          icon: s.$3,
          archived: false,
        ),
      );
    }
    final first = DateTime(_now.year, _now.month - 5, 1, 8);
    for (final a in accounts) {
      if (a.opening != 0) {
        _add('opening_balance', first, null, 'Saldo inicial', [(a, a.opening)]);
      }
    }
    const foods = ['Supermercado', 'Almuerzo', 'Pulpería', 'Cena con amigos', 'Café'];
    const rides = ['Combustible', 'Taxi', 'Bus', 'Estacionamiento'];
    for (var m = 5; m >= 0; m--) {
      DateTime d(int day, [int hour = 12]) =>
          DateTime(_now.year, _now.month - m, day, hour);
      _add('income', d(1, 9), _cat('Salario'), 'Pago mensual', [(_acc('Banco Atlántida'), 2800000)]);
      if (m % 2 == 0) {
        _add('income', d(14, 15), _cat('Freelance'), 'Proyecto web', [(_acc('Banco Atlántida'), _between(300000, 650000))]);
      }
      _add('expense', d(5, 10), _cat('Hogar'), 'Alquiler', [(_acc('Banco Atlántida'), -800000)]);
      _add('expense', d(12, 11), _cat('Hogar'), 'Energía e internet', [(_acc('Banco Atlántida'), -_between(90000, 160000))]);
      for (var i = 0; i < 7; i++) {
        _add('expense', d(2 + _rand.nextInt(26), 13), _cat('Alimentación'), foods[_rand.nextInt(5)],
            [(_rand.nextBool() ? _acc('Efectivo') : _acc('Tarjeta Visa'), -_between(18000, 95000))]);
      }
      for (var i = 0; i < 5; i++) {
        _add('expense', d(2 + _rand.nextInt(26), 8), _cat('Transporte'), rides[_rand.nextInt(4)],
            [(_acc('Efectivo'), -_between(4000, 38000))]);
      }
      _add('expense', d(9, 17), _cat('Salud'), m.isEven ? 'Farmacia' : 'Consulta médica', [(_acc('Tarjeta Visa'), -_between(30000, 120000))]);
      if (m.isOdd) {
        _add('expense', d(21, 18), _cat('Compras'), 'Electrónica', [(_acc('Tarjeta Visa'), -_between(150000, 420000))]);
      }
      _add('transfer', d(20, 10), null, 'Pago de tarjeta', [(_acc('Banco Atlántida'), -600000), (_acc('Tarjeta Visa'), 600000)]);
    }
  }

  BigInt balance(AuditAccount a) {
    var total = BigInt.zero;
    for (final m in movements) {
      for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
        if (e['account_id'] == a.id) total += BigInt.parse(e['amount_minor'] as String);
      }
    }
    return total;
  }
}

class FakeAuth implements AuthGateway {
  FakeAuth(this._id);
  String? _id;
  final _changes = StreamController<String?>.broadcast();
  @override
  String? get userId => _id;
  @override
  String? get email => _id == null ? null : 'demo@example.invalid';
  @override
  Stream<String?> get changes => _changes.stream;
  @override
  Future<String> accessToken() async => 'audit';
  @override
  Future<void> signIn(String email, String password) async {
    _id = 'u-1';
    _changes.add(_id);
  }

  @override
  Future<bool> signUp(String email, String password) async => false;
  @override
  Future<void> signOut() async {
    _id = null;
    _changes.add(null);
  }
}

class FakeFinance implements FinanceRepository {
  FakeFinance(this.data);
  final AuditData data;
  @override
  Future<List<Workspace>> workspaces() async => [_workspace];
  @override
  Future<List<Account>> accounts(String workspaceId) async => [
    for (final a in data.accounts)
      Account(
        id: a.id,
        name: a.name,
        currency: a.currency,
        balance: data.balance(a),
        included: true,
        archived: false,
        kind: a.kind,
      ),
  ];
  @override
  Future<Account> saveAccount(String w, Map<String, Object?> d, {String? id}) async =>
      (await accounts(w)).first;
  @override
  Future<Account> archiveAccount(String w, String id, bool archived) async =>
      (await accounts(w)).first;
  @override
  Future<List<Category>> categories(String workspaceId) async => data.categories;
  @override
  Future<Category> saveCategory(String w, Map<String, Object?> d, {String? id}) async =>
      data.categories.first;
  @override
  Future<Category> archiveCategory(String w, String id, bool archived) async =>
      data.categories.first;
}

class FakeMovements implements MovementRepository {
  FakeMovements(this.data);
  final AuditData data;
  @override
  Future<MovementPage> movements(String workspace, Map<String, String> f) async {
    final all = data.movements.where((m) {
      if (f['kind'] != null && m['kind'] != f['kind']) return false;
      if (f['categoryId'] != null && m['category_id'] != f['categoryId']) return false;
      if (f['accountId'] != null &&
          !(m['entries'] as List).any((e) => e['account_id'] == f['accountId'])) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => (b['occurred_at'] as String).compareTo(a['occurred_at'] as String));
    final totals = <String, (BigInt, BigInt)>{};
    for (final m in all) {
      if (m['kind'] != 'income' && m['kind'] != 'expense') continue;
      for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
        final amount = BigInt.parse(e['amount_minor'] as String).abs();
        final cur = e['currency'] as String;
        final t = totals[cur] ?? (BigInt.zero, BigInt.zero);
        totals[cur] = m['kind'] == 'income' ? (t.$1 + amount, t.$2) : (t.$1, t.$2 + amount);
      }
    }
    final offset = int.tryParse(f['offset'] ?? '0') ?? 0;
    return MovementPage({
      'items': all.skip(offset).take(int.tryParse(f['limit'] ?? '25') ?? 25).toList(),
      'total': all.length,
      'summary': [
        for (final e in totals.entries)
          {'currency': e.key, 'income_minor': '${e.value.$1}', 'expense_minor': '${e.value.$2}'},
      ],
    });
  }

  @override
  Future<void> saveMovement(String w, Map<String, Object?> d, {String? id}) async {}
  @override
  Future<void> cancelMovement(String w, String id) async {}
  @override
  Future<List<Map<String, dynamic>>> revisions(String w, String id) async => [];
}

class FakeStatistics implements StatisticsRepository {
  FakeStatistics(this.data);
  final AuditData data;
  @override
  Future<Statistics> statistics(String workspace, Map<String, String> f) async {
    final totals = <String, List<BigInt>>{}; // income, expense, count
    final monthly = <String, Map<String, dynamic>>{};
    final cats = <String, Map<String, dynamic>>{};
    for (final m in data.movements) {
      final kind = m['kind'] as String;
      if (kind != 'income' && kind != 'expense') continue;
      final when = DateTime.parse(m['occurred_at'] as String).toLocal();
      final day =
          '${when.year}-${when.month.toString().padLeft(2, '0')}-${when.day.toString().padLeft(2, '0')}';
      if (day.compareTo(f['from']!) < 0 || day.compareTo(f['to']!) > 0) continue;
      for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
        final cur = e['currency'] as String;
        if (f['currency'] != null && f['currency'] != cur) continue;
        if (f['accountId'] != null && f['accountId'] != e['account_id']) continue;
        final amount = BigInt.parse(e['amount_minor'] as String).abs();
        final t = totals.putIfAbsent(cur, () => [BigInt.zero, BigInt.zero, BigInt.zero]);
        t[kind == 'income' ? 0 : 1] += amount;
        t[2] += BigInt.one;
        final month = day.substring(0, 7);
        final row = monthly.putIfAbsent(
          '$month|$cur',
          () => {'month': month, 'currency': cur, 'income': BigInt.zero, 'expense': BigInt.zero},
        );
        row[kind] = (row[kind] as BigInt) + amount;
        final key = '$cur|$kind|${m['category_id']}';
        final c = cats.putIfAbsent(
          key,
          () => {
            'currency': cur,
            'kind': kind,
            'id': m['category_id'],
            'name': m['category_name'] ?? 'Sin categoría',
            'amount': BigInt.zero,
            'count': 0,
          },
        );
        c['amount'] = (c['amount'] as BigInt) + amount;
        c['count'] = (c['count'] as int) + 1;
      }
    }
    final months = monthly.values.toList()
      ..sort((a, b) => (a['month'] as String).compareTo(b['month'] as String));
    return Statistics({
      'timezone': 'America/Tegucigalpa',
      'from': f['from'],
      'to': f['to'],
      'totals': [
        for (final e in totals.entries)
          {
            'currency': e.key,
            'income': '${e.value[0]}',
            'expense': '${e.value[1]}',
            'net': '${e.value[0] - e.value[1]}',
            'count': e.value[2].toInt(),
          },
      ],
      'monthly': [
        for (final r in months)
          {
            'month': r['month'],
            'currency': r['currency'],
            'income': '${r['income']}',
            'expense': '${r['expense']}',
            'net': '${(r['income'] as BigInt) - (r['expense'] as BigInt)}',
          },
      ],
      'categories': [
        for (final c in cats.values) {...c, 'amount': '${c['amount']}'},
      ],
    });
  }
}

class FakeSettings implements SettingsRepository {
  @override
  Future<ProfileSettings> profile() async =>
      const ProfileSettings('Marvin', 'America/Tegucigalpa');
  @override
  Future<void> saveProfile(String name, String timezone) async {}
  @override
  Future<WorkspaceSettings> saveWorkspace(String id, String name, String currency) async =>
      WorkspaceSettings(name, currency);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics();
  final q = Uri.base.queryParameters;
  final data = AuditData();
  runApp(
    MoneyManagerApp(
      session: SessionController(FakeAuth(q['in'] == '1' ? 'u-1' : null)),
      repository: FakeFinance(data),
      movements: FakeMovements(data),
      statistics: FakeStatistics(data),
      settings: FakeSettings(),
      theme: ThemeController(
        initial: q['theme'] == 'dark' ? ThemeMode.dark : ThemeMode.light,
        persist: false,
      ),
    ),
  );
}
