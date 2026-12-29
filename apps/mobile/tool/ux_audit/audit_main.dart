// UX audit harness: runs the real MoneyManagerApp with in-memory fake repositories.
// No Supabase, no network. Query params: ?in=1 (signed in), ?theme=dark.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/server_warmup.dart';
import 'package:money_manager/core/mascot/mascot_store.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/biometric_lock.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/auth/workspace_protection.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/backups/backup_files.dart';
import 'package:money_manager/features/backups/backup_repository.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/inbox/inbox_repository.dart';
import 'package:money_manager/features/movements/movement_repository.dart';
import 'package:money_manager/features/settings/settings_repository.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/workspace_repository.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Personal',
  currency: 'HNL',
  role: 'owner',
);

class AuditAccount {
  const AuditAccount(
    this.id,
    this.name,
    this.kind,
    this.currency,
    this.opening, {
    this.color,
    this.design,
  });
  final String id, name, kind, currency;
  final int opening;

  /// El color y el fondo que la persona eligió para la tarjeta.
  final String? color, design;
}

/// `normal` (datos ya ordenados), `legacy` (como una importación: categorías con
/// el icono genérico y cuentas «Otra») o `empty` (espacio recién creado).
class AuditData {
  AuditData([this.mode = 'normal']) {
    _seed();
  }
  final String mode;
  final categories = <Category>[];
  List<AuditAccount> accounts = [];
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
    if (mode == 'empty') return;
    final legacy = mode == 'legacy';
    // Copia modificable: los asistentes de la app cambian el tipo de las cuentas.
    accounts = List.of(
      legacy
          ? const [
              AuditAccount('a-cash', 'Efectivo', 'other', 'HNL', 350000),
              AuditAccount(
                'a-bank',
                'Banco Atlántida',
                'other',
                'HNL',
                4200000,
              ),
              AuditAccount('a-card', 'Tarjeta Visa', 'other', 'HNL', 0),
              AuditAccount('a-usd', 'Ahorros USD', 'other', 'USD', 120000),
              AuditAccount('a-nom', 'Ficohsa nómina', 'other', 'HNL', 0),
              AuditAccount('a-caja', 'Caja chica', 'other', 'HNL', 0),
              AuditAccount('a-fam', 'Préstamo familia', 'other', 'HNL', 0),
            ]
          : const [
              AuditAccount(
                'a-cash',
                'Efectivo',
                'cash',
                'HNL',
                350000,
                design: 'waves',
              ),
              AuditAccount(
                'a-bank',
                'Banco Atlántida',
                'bank',
                'HNL',
                4200000,
                color: '#1f3fa0',
                design: 'topo',
              ),
              AuditAccount(
                'a-card',
                'Tarjeta Visa',
                'credit',
                'HNL',
                0,
                design: 'diagonal',
              ),
              AuditAccount(
                'a-usd',
                'Ahorros USD',
                'bank',
                'USD',
                120000,
                color: '#8e2f5a',
                design: 'gradient',
              ),
            ],
    );
    const specs = [
      ('Salario', 'income', 'briefcase-business', '#2f9e6b'),
      ('Freelance', 'income', 'banknote', '#0ea5a4'),
      ('Alimentación', 'expense', 'utensils', '#f97316'),
      ('Transporte', 'expense', 'car', '#3b82f6'),
      ('Hogar', 'expense', 'house', '#a16207'),
      ('Salud', 'expense', 'heart', '#e11d48'),
      ('Compras', 'expense', 'shopping-cart', '#8b5cf6'),
      ('Regalos', 'expense', 'gift', '#ec4899'),
      ('Suscripciones', 'expense', 'tag', '#0ea5a4'),
      ('Mascotas', 'expense', 'heart', '#84cc16'),
    ];
    for (final (i, s) in specs.indexed) {
      categories.add(
        Category(
          id: 'c-$i',
          name: s.$1,
          kind: s.$2,
          color: legacy ? null : s.$4,
          icon: legacy ? 'tag' : s.$3,
          archived: false,
        ),
      );
    }
    if (legacy) {
      // Lo que suele traer una importación: muchos nombres, ningún icono.
      const extra = [
        ('Restaurantes', 'expense'),
        ('Café', 'expense'),
        ('Gasolina', 'expense'),
        ('Taxi', 'expense'),
        ('Alquiler', 'expense'),
        ('Agua', 'expense'),
        ('Luz', 'expense'),
        ('Internet', 'expense'),
        ('Teléfono', 'expense'),
        ('Farmacia', 'expense'),
        ('Educación', 'expense'),
        ('Ropa', 'expense'),
        ('Cine', 'expense'),
        ('Vacaciones', 'expense'),
        ('Impuestos', 'expense'),
        ('Seguro', 'expense'),
        ('Otros gastos', 'expense'),
        ('Cosas raras', 'expense'),
        ('Intereses', 'income'),
        ('Otros ingresos', 'income'),
        ('Aguinaldo', 'income'),
      ];
      for (final (i, e) in extra.indexed) {
        categories.add(
          Category(
            id: 'x-$i',
            name: e.$1,
            kind: e.$2,
            color: null,
            icon: 'tag',
            archived: false,
          ),
        );
      }
    }
    final first = DateTime(_now.year, _now.month - 5, 1, 8);
    for (final a in accounts) {
      if (a.opening != 0) {
        _add('opening_balance', first, null, 'Saldo inicial', [(a, a.opening)]);
      }
    }
    const foods = [
      'Supermercado',
      'Almuerzo',
      'Pulpería',
      'Cena con amigos',
      'Café',
    ];
    const rides = ['Combustible', 'Taxi', 'Bus', 'Estacionamiento'];
    for (var m = 5; m >= 0; m--) {
      DateTime d(int day, [int hour = 12]) =>
          DateTime(_now.year, _now.month - m, day, hour);
      _add('income', d(1, 9), _cat('Salario'), 'Pago mensual', [
        (_acc('Banco Atlántida'), 2800000),
      ]);
      if (m % 2 == 0) {
        _add('income', d(14, 15), _cat('Freelance'), 'Proyecto web', [
          (_acc('Banco Atlántida'), _between(300000, 650000)),
        ]);
      }
      _add('expense', d(5, 10), _cat('Hogar'), 'Alquiler', [
        (_acc('Banco Atlántida'), -800000),
      ]);
      _add('expense', d(12, 11), _cat('Hogar'), 'Energía e internet', [
        (_acc('Banco Atlántida'), -_between(90000, 160000)),
      ]);
      for (var i = 0; i < 7; i++) {
        _add(
          'expense',
          d(2 + _rand.nextInt(26), 13),
          _cat('Alimentación'),
          foods[_rand.nextInt(5)],
          [
            (
              _rand.nextBool() ? _acc('Efectivo') : _acc('Tarjeta Visa'),
              -_between(18000, 95000),
            ),
          ],
        );
      }
      for (var i = 0; i < 5; i++) {
        _add(
          'expense',
          d(2 + _rand.nextInt(26), 8),
          _cat('Transporte'),
          rides[_rand.nextInt(4)],
          [(_acc('Efectivo'), -_between(4000, 38000))],
        );
      }
      _add(
        'expense',
        d(9, 17),
        _cat('Salud'),
        m.isEven ? 'Farmacia' : 'Consulta médica',
        [(_acc('Tarjeta Visa'), -_between(30000, 120000))],
      );
      if (m.isOdd) {
        _add('expense', d(21, 18), _cat('Compras'), 'Electrónica', [
          (_acc('Tarjeta Visa'), -_between(150000, 420000)),
        ]);
      }
      _add('expense', d(16, 19), _cat('Suscripciones'), 'Streaming', [
        (_acc('Tarjeta Visa'), -_between(9000, 16000)),
      ]);
      if (m % 2 == 1) {
        _add('expense', d(25, 16), _cat('Regalos'), 'Cumpleaños', [
          (_acc('Efectivo'), -_between(25000, 80000)),
        ]);
      }
      if (m % 3 == 0) {
        _add('expense', d(7, 12), _cat('Mascotas'), 'Veterinario', [
          (_acc('Efectivo'), -_between(20000, 60000)),
        ]);
      }
      _add('transfer', d(20, 10), null, 'Pago de tarjeta', [
        (_acc('Banco Atlántida'), -600000),
        (_acc('Tarjeta Visa'), 600000),
      ]);
    }
  }

  BigInt balance(AuditAccount a) {
    var total = BigInt.zero;
    for (final m in movements) {
      for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
        if (e['account_id'] == a.id) {
          total += BigInt.parse(e['amount_minor'] as String);
        }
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
  Future<void> sendPasswordReset(String email) async {}
  final recoveryEvents = StreamController<void>.broadcast();
  @override
  Stream<void> get recoveries => recoveryEvents.stream;
  @override
  Future<void> updatePassword(String password) async {}
  @override
  Future<void> signOutOthers() async {}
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
  Future<List<Workspace>> workspaces() async {
    // ?slow=ms imita un servidor que tarda en contestar la primera vez, para
    // ver la pantalla de carga y la cortina del arranque.
    final slow = int.tryParse(Uri.base.queryParameters['slow'] ?? '');
    if (slow != null && !_waited) {
      _waited = true;
      await Future<void>.delayed(Duration(milliseconds: slow));
    }
    return [_workspace];
  }

  bool _waited = false;
  @override
  Future<List<Account>> accounts(String workspaceId) async {
    // ?wait=ms deja las pantallas en sus esqueletos de carga ese tiempo.
    final wait = int.tryParse(Uri.base.queryParameters['wait'] ?? '');
    if (wait != null) await Future<void>.delayed(Duration(milliseconds: wait));
    return _accounts();
  }

  List<Account> _accounts() => [
    for (final a in data.accounts)
      Account(
        id: a.id,
        name: a.name,
        currency: a.currency,
        balance: data.balance(a),
        included: true,
        archived: false,
        kind: a.kind,
        color: a.color,
        cardDesign: a.design ?? 'plain',
      ),
  ];
  @override
  Future<Account> saveAccount(
    String w,
    Map<String, Object?> d, {
    String? id,
  }) async {
    final at = data.accounts.indexWhere((a) => a.id == id);
    if (at >= 0) {
      final old = data.accounts[at];
      data.accounts[at] = AuditAccount(
        old.id,
        d['name'] as String? ?? old.name,
        d['kind'] as String? ?? old.kind,
        old.currency,
        old.opening,
        color: d['color'] as String? ?? old.color,
        design: d['cardDesign'] as String? ?? old.design,
      );
    }
    return (await accounts(w)).first;
  }

  @override
  Future<Account> archiveAccount(String w, String id, bool archived) async =>
      (await accounts(w)).first;
  @override
  Future<List<Category>> categories(String workspaceId) async =>
      data.categories;
  @override
  Future<Category> saveCategory(
    String w,
    Map<String, Object?> d, {
    String? id,
  }) async {
    final at = data.categories.indexWhere((c) => c.id == id);
    final old = at >= 0 ? data.categories[at] : null;
    final saved = Category(
      id: id ?? 'n-${data.categories.length}',
      name: d['name'] as String,
      kind: old?.kind ?? d['kind'] as String? ?? 'expense',
      color: d['color'] as String?,
      icon: d['icon'] as String?,
      archived: false,
    );
    if (at >= 0) {
      data.categories[at] = saved;
    } else {
      data.categories.add(saved);
    }
    return saved;
  }

  @override
  Future<Category> archiveCategory(String w, String id, bool archived) async =>
      data.categories.first;
}

class FakeMovements implements MovementRepository {
  FakeMovements(this.data);
  final AuditData data;

  // Sin servidor de sugerencias: la hoja usa las de los movimientos recientes.
  @override
  Future<List<String>> noteSuggestions(
    String workspace, {
    required String kind,
    String? categoryId,
  }) async => throw StateError('Sin sugerencias del servidor en la auditoría');
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> f,
  ) async {
    String fold(Object? text) => '$text'
        .toLowerCase()
        .replaceAll(RegExp('[áàäâã]'), 'a')
        .replaceAll(RegExp('[éèëê]'), 'e')
        .replaceAll(RegExp('[íìïî]'), 'i')
        .replaceAll(RegExp('[óòöôõ]'), 'o')
        .replaceAll(RegExp('[úùüû]'), 'u')
        .replaceAll('ñ', 'n');
    final q = fold(f['q'] ?? '');
    final all =
        data.movements.where((m) {
          if (m['deleted_at'] != null && f['includeCancelled'] != 'true') {
            return false;
          }
          if (q.isNotEmpty &&
              ![
                m['note'],
                m['category_name'],
                for (final e in (m['entries'] as List)) e['account_name'],
              ].any((text) => fold(text).contains(q))) {
            return false;
          }
          if (f['kind'] != null && m['kind'] != f['kind']) return false;
          // Como la API: «from» incluido, «to» excluido.
          final at = DateTime.parse(m['occurred_at'] as String);
          if (f['from'] != null && at.isBefore(DateTime.parse(f['from']!))) {
            return false;
          }
          if (f['to'] != null && !at.isBefore(DateTime.parse(f['to']!))) {
            return false;
          }
          if (f['categoryId'] != null && m['category_id'] != f['categoryId']) {
            return false;
          }
          if (f['accountId'] != null &&
              !(m['entries'] as List).any(
                (e) => e['account_id'] == f['accountId'],
              )) {
            return false;
          }
          return true;
        }).toList()..sort(
          (a, b) => (b['occurred_at'] as String).compareTo(
            a['occurred_at'] as String,
          ),
        );
    final totals = <String, (BigInt, BigInt)>{};
    for (final m in all) {
      if (m['kind'] != 'income' && m['kind'] != 'expense') continue;
      for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
        final amount = BigInt.parse(e['amount_minor'] as String).abs();
        final cur = e['currency'] as String;
        final t = totals[cur] ?? (BigInt.zero, BigInt.zero);
        totals[cur] = m['kind'] == 'income'
            ? (t.$1 + amount, t.$2)
            : (t.$1, t.$2 + amount);
      }
    }
    final offset = int.tryParse(f['offset'] ?? '0') ?? 0;
    return MovementPage({
      'items': all
          .skip(offset)
          .take(int.tryParse(f['limit'] ?? '25') ?? 25)
          .toList(),
      'total': all.length,
      'summary': [
        for (final e in totals.entries)
          {
            'currency': e.key,
            'income_minor': '${e.value.$1}',
            'expense_minor': '${e.value.$2}',
          },
      ],
    });
  }

  @override
  Future<String?> saveMovement(
    String w,
    Map<String, Object?> d, {
    String? id,
  }) async => null;
  @override
  Future<void> cancelMovement(String w, String id) async {
    for (final m in data.movements.where((m) => m['id'] == id)) {
      m['deleted_at'] = '2026-10-10T12:00:00Z';
    }
  }

  @override
  Future<void> restoreMovement(String w, String id) async {
    for (final m in data.movements.where((m) => m['id'] == id)) {
      m['deleted_at'] = null;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> revisions(String w, String id) async => [];
}

typedef _Flow = ({
  DateTime day,
  String currency,
  String kind,
  String? categoryId,
  String? category,
  String account,
  BigInt amount,
});

/// Imita las reglas de la API: fechas civiles locales, ingresos y gastos sin
/// transferencias ni saldos iniciales, tramos con ceros y saldo con todo.
/// Avisos del banco «Por confirmar», inventados.
class FakeInbox implements InboxRepository {
  FakeInbox() {
    final now = DateTime.now();
    DateTime at(int days, int hour, int minute) =>
        DateTime(now.year, now.month, now.day - days, hour, minute);
    var n = 0;
    void add(
      String provider,
      String kind,
      int amount,
      DateTime when,
      String description, {
      String? instrument,
      String? account,
      Map<String, dynamic>? duplicate,
    }) => items.add(
      PendingMovement({
        'id': 'p-${n++}',
        'provider': provider,
        'kind': kind,
        'amount_minor': '$amount',
        'currency': 'HNL',
        'occurred_at': when.toUtc().toIso8601String(),
        'description': description,
        'instrument': instrument,
        'suggested_account_id': account,
        'duplicate': duplicate,
        'related_id': null,
      }),
    );
    add(
      'bac',
      'expense',
      14500,
      at(0, 10, 32),
      'Cafe Del Parque',
      instrument: '4521',
      account: 'a-card',
    );
    add(
      'bac',
      'expense',
      80000,
      at(0, 8, 10),
      'Gasolinera Puma Norte',
      instrument: '4521',
      account: 'a-card',
    );
    add(
      'atlantida',
      'expense',
      124560,
      at(1, 18, 5),
      'Supermercado La Colonia',
      instrument: '3307',
    );
    add(
      'kash',
      'expense',
      150000,
      at(1, 20, 52),
      'Kash a Ana López',
      instrument: '9012',
      account: 'a-cash',
      duplicate: {
        'id': 'm-1000',
        'note': 'Préstamo Ana',
        'occurred_at': at(1, 21, 0).toUtc().toIso8601String(),
      },
    );
    add(
      'promerica',
      'income',
      1500000,
      at(2, 14, 16),
      'Planilla Empresa · Primera Quincena',
      account: 'a-nom',
    );
  }
  final items = <PendingMovement>[];
  @override
  Future<List<PendingMovement>> pending(String workspace) async =>
      List.of(items);
  @override
  Future<void> confirm(String w, String id, Map<String, Object?> data) async =>
      items.removeWhere((i) => i.id == id);
  @override
  Future<void> discard(String w, String id) async {}
  @override
  Future<void> restore(String w, String id) async {}
  @override
  Future<List<NoticeKey>> keys(String workspace) async => [
    NoticeKey({
      'id': 'k-1',
      'hint': 'Q7xe',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'last_used_at': DateTime.now().toUtc().toIso8601String(),
    }),
  ];
  @override
  Future<String> createKey(String workspace) async =>
      'pisto_nk_9fKq2LmZ7vT1sXw4bN8cR3hY6uJ0pE5aDgQ7xe';
  @override
  Future<void> revokeKey(String w, String id) async {}
}

class FakeStatistics implements StatisticsRepository {
  @override
  Future<CategoryNotes> categoryNotes(
    String workspace,
    Map<String, String> filters,
  ) async => CategoryNotes({
    'items': <Map<String, dynamic>>[],
    'unnamed': {'amount': '0', 'count': 0},
    'rest': {'amount': '0', 'count': 0},
    'total': {'amount': '0', 'count': 0},
  });

  FakeStatistics(this.data);
  final AuditData data;

  static DateTime _civil(String day) {
    final p = day.split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static DateTime _start(DateTime d, String g) => switch (g) {
    'day' => d,
    'week' => DateTime(d.year, d.month, d.day - (d.weekday - 1)),
    _ => DateTime(d.year, d.month),
  };
  static DateTime _next(DateTime d, String g) => switch (g) {
    'day' => DateTime(d.year, d.month, d.day + 1),
    'week' => DateTime(d.year, d.month, d.day + 7),
    _ => DateTime(d.year, d.month + 1),
  };
  static DateTime _end(DateTime d, String g) => switch (g) {
    'day' => d,
    'week' => DateTime(d.year, d.month, d.day + 6),
    _ => DateTime(d.year, d.month + 1, 0),
  };
  static List<DateTime> _periods(DateTime from, DateTime to, String g) => [
    for (var s = _start(from, g); !s.isAfter(_start(to, g)); s = _next(s, g)) s,
  ];

  static DateTime _localDay(Map<String, dynamic> m) {
    final w = DateTime.parse(m['occurred_at'] as String).toLocal();
    return DateTime(w.year, w.month, w.day);
  }

  List<_Flow> _flows(String? account) => [
    for (final m in data.movements)
      if (m['kind'] == 'income' || m['kind'] == 'expense')
        for (final e in (m['entries'] as List).cast<Map<String, dynamic>>())
          if (account == null || e['account_id'] == account)
            (
              day: _localDay(m),
              currency: e['currency'] as String,
              kind: m['kind'] as String,
              categoryId: m['category_id'] as String?,
              category: m['category_name'] as String?,
              account: e['account_id'] as String,
              amount: BigInt.parse(e['amount_minor'] as String).abs(),
            ),
  ];

  Map<String, dynamic> _aggregate(
    List<_Flow> flows,
    DateTime from,
    DateTime to,
  ) {
    final inRange = flows.where(
      (f) => !f.day.isBefore(from) && !f.day.isAfter(to),
    );
    final totals = <String, List<BigInt>>{};
    final cats = <String, Map<String, dynamic>>{};
    for (final f in inRange) {
      final t = totals.putIfAbsent(
        f.currency,
        () => [BigInt.zero, BigInt.zero, BigInt.zero],
      );
      t[f.kind == 'income' ? 0 : 1] += f.amount;
      t[2] += BigInt.one;
      final c = cats.putIfAbsent(
        '${f.currency}|${f.kind}|${f.categoryId}',
        () => {
          'currency': f.currency,
          'kind': f.kind,
          'id': f.categoryId,
          'name': f.category ?? 'Sin categoría',
          'amount': BigInt.zero,
          'count': 0,
        },
      );
      c['amount'] = (c['amount'] as BigInt) + f.amount;
      c['count'] = (c['count'] as int) + 1;
    }
    return {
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
      'categories': [
        for (final c in cats.values) {...c, 'amount': '${c['amount']}'},
      ],
    };
  }

  List<Map<String, dynamic>> _series(
    List<_Flow> flows,
    DateTime from,
    DateTime to,
    String g,
    Iterable<String> currencies,
  ) {
    final sums = <String, List<BigInt>>{};
    for (final f in flows) {
      if (f.day.isBefore(from) || f.day.isAfter(to)) continue;
      final k = '${_key(_start(f.day, g))}|${f.currency}';
      sums.putIfAbsent(
        k,
        () => [BigInt.zero, BigInt.zero],
      )[f.kind == 'income' ? 0 : 1] += f.amount;
    }
    final codes = currencies.toList()..sort();
    return [
      for (final period in _periods(from, to, g))
        for (final cur in codes)
          {
            'period': _key(period),
            'currency': cur,
            'income':
                '${(sums['${_key(period)}|$cur'] ?? [BigInt.zero, BigInt.zero])[0]}',
            'expense':
                '${(sums['${_key(period)}|$cur'] ?? [BigInt.zero, BigInt.zero])[1]}',
            'net':
                '${(sums['${_key(period)}|$cur'] ?? [BigInt.zero, BigInt.zero])[0] - (sums['${_key(period)}|$cur'] ?? [BigInt.zero, BigInt.zero])[1]}',
          },
    ];
  }

  @override
  Future<Statistics> statistics(String workspace, Map<String, String> f) async {
    final from = _civil(f['from']!), to = _civil(f['to']!);
    final g = f['granularity'] ?? 'month';
    final flows = _flows(f['accountId']);
    final current = _aggregate(flows, from, to);
    final currencies = [
      for (final t in current['totals'] as List)
        (t as Map)['currency'] as String,
    ];
    final length = to.difference(from).inDays + 1;
    final previousTo = DateTime(from.year, from.month, from.day - 1);
    final previousFrom = DateTime(
      previousTo.year,
      previousTo.month,
      previousTo.day - (length - 1),
    );
    return Statistics({
      'timezone': 'America/Tegucigalpa',
      'from': f['from'],
      'to': f['to'],
      'granularity': g,
      ...current,
      'monthly': _series(flows, from, to, 'month', currencies)
          .map((r) => {...r, 'month': (r['period'] as String).substring(0, 7)})
          .toList(),
      'series': _series(flows, from, to, g, currencies),
      if (f['compare'] == 'previous')
        'previous': {
          'from': _key(previousFrom),
          'to': _key(previousTo),
          ..._aggregate(flows, previousFrom, previousTo),
        },
    });
  }

  @override
  Future<BalanceSeries> balanceSeries(
    String workspace,
    Map<String, String> f,
  ) async {
    final from = _civil(f['from']!), to = _civil(f['to']!);
    final g = f['granularity'] ?? 'day';
    final opening = <String, BigInt>{};
    final deltas = <String, BigInt>{};
    for (final m in data.movements) {
      final day = _localDay(m);
      if (day.isAfter(to)) continue;
      for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
        if (f['accountId'] != null && e['account_id'] != f['accountId']) {
          continue;
        }
        final cur = e['currency'] as String;
        final amount = BigInt.parse(e['amount_minor'] as String);
        opening.putIfAbsent(cur, () => BigInt.zero);
        if (day.isBefore(from)) {
          opening[cur] = opening[cur]! + amount;
        } else {
          final k = '${_key(_start(day, g))}|$cur';
          deltas[k] = (deltas[k] ?? BigInt.zero) + amount;
        }
      }
    }
    final series = <Map<String, dynamic>>[];
    for (final cur in opening.keys.toList()..sort()) {
      var running = opening[cur]!;
      final points = <Map<String, dynamic>>[];
      for (final period in _periods(from, to, g)) {
        running += deltas['${_key(period)}|$cur'] ?? BigInt.zero;
        final end = _end(period, g);
        points.add({
          'period': _key(period),
          'end': _key(end.isAfter(to) ? to : end),
          'balance': '$running',
        });
      }
      series.add({
        'currency': cur,
        'start': '${opening[cur]}',
        'points': points,
      });
    }
    return BalanceSeries({'series': series});
  }
}

class FakeSettings implements SettingsRepository {
  @override
  Future<ProfileSettings> profile() async =>
      const ProfileSettings('Marvin', 'America/Tegucigalpa');
  @override
  Future<void> saveProfile(String name, String timezone) async {}
  @override
  Future<WorkspaceSettings> saveWorkspace(
    String id,
    String name,
    String currency,
  ) async => WorkspaceSettings(name, currency);
}

// Espacios, respaldos y seguridad: lo que la app real conecta y aparece en «Más».
class FakeWorkspaces implements WorkspaceRepository {
  @override
  Future<Workspace> create(
    String operation,
    String name,
    String currency,
    bool defaults,
  ) async =>
      Workspace(id: 'ws-new', name: name, currency: currency, role: 'owner');
  @override
  Future<void> update(String id, String name, String currency) async {}
}

class FakeBackups implements BackupRepository {
  @override
  Future<BackupPreview> preview(
    String workspace,
    BackupFile file,
    String offset,
  ) async => BackupPreview({
    'previewId': 'p-1',
    'expiresAt': DateTime.now()
        .add(const Duration(minutes: 30))
        .toUtc()
        .toIso8601String(),
    'accounts': [
      {
        'id': 'a1',
        'name': 'Efectivo',
        'currency': 'HNL',
        'expectedMinor': '350000',
      },
      {
        'id': 'a2',
        'name': 'Banco Atlántida',
        'currency': 'HNL',
        'expectedMinor': '4200000',
      },
      {
        'id': 'a3',
        'name': 'Ahorros USD',
        'currency': 'USD',
        'expectedMinor': '120000',
        'archived': true,
      },
    ],
    'categories': [
      {'name': 'Alimentación', 'kind': 'expense'},
      {'name': 'Transporte', 'kind': 'expense'},
      {'name': 'Salario', 'kind': 'income'},
    ],
    'samples': [
      {
        'kind': 'expense',
        'accountId': 'a1',
        'amountMinor': '-18200',
        'occurredAt': '2026-10-03T12:00:00Z',
        'note': 'Taxi',
      },
      {
        'kind': 'income',
        'accountId': 'a2',
        'amountMinor': '2500000',
        'occurredAt': '2026-10-01T12:00:00Z',
        'note': 'Sueldo',
      },
    ],
    'warnings': [
      'Fotos, recordatorios, presupuestos, etiquetas y datos de sincronización/perfil no se importan.',
      'Las cuentas se crean como «Otra» y los iconos de categorías como «General»; puedes editarlos después.',
    ],
    'movementCount': 1324,
  });
  @override
  Future<String> confirm(String workspace, String preview, String name) async =>
      'ws-imported';
  @override
  Future<Uint8List> export(String workspace) async => Uint8List(8);
}

class FakeBackupFiles implements BackupFiles {
  @override
  Future<BackupFile?> pick() async =>
      BackupFile('mis-gastos.mmbackup', Uint8List.fromList([1, 2, 3]));
  @override
  Future<bool> save(String name, Uint8List bytes) async => true;
}

class _Allowed implements BiometricGateway {
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> authenticate() async => true;
}

class _MemoryBiometric implements BiometricPreferences {
  final _values = <String, bool>{};
  @override
  Future<bool> read(String user) async => _values[user] ?? false;
  @override
  Future<void> write(String user, bool value) async => _values[user] = value;
  final _grace = <String, int>{};
  @override
  Future<int?> readGrace(String user) async => _grace[user];
  @override
  Future<void> writeGrace(String user, int minutes) async =>
      _grace[user] = minutes;
}

class _MemoryProtection implements WorkspaceProtectionPreferences {
  final _values = <String, bool>{};
  @override
  Future<bool> read(String user, String workspace) async =>
      _values['$user|$workspace'] ?? false;
  @override
  Future<void> write(String user, String workspace, bool protected) async =>
      _values['$user|$workspace'] = protected;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics();
  final q = Uri.base.queryParameters;
  final data = AuditData(q['data'] ?? 'normal');
  final auth = FakeAuth(q['in'] == '1' ? 'u-1' : null);
  final biometricLock = BiometricLock(
    gateway: _Allowed(),
    preferences: _MemoryBiometric(),
  );
  await biometricLock.bind(auth.userId);
  // ?mascot=barrito|guara|none elige la mascota (sin él, Bony).
  final mascot = q['mascot'];
  if (mascot != null) {
    await MascotStore.instance.choose(
      MascotKind.values.where((k) => k.name == mascot).firstOrNull,
    );
  }
  // ?asleep=ms: el servidor duerme ese tiempo (con 0 no hay conexión) y luego
  // contesta; ?usual=s es lo que tardó las veces anteriores.
  final asleep = int.tryParse(q['asleep'] ?? '');
  if (asleep != null) {
    final usual = int.tryParse(q['usual'] ?? '');
    ServerWarmup.instance = ServerWarmup(
      transport: MockClient((_) async {
        if (asleep == 0) throw http.ClientException('Sin conexión');
        await Future<void>.delayed(Duration(milliseconds: asleep));
        return http.Response('{"status":"ok"}', 200);
      }),
    );
    ServerWarmup.instance
      ..start('https://example.test')
      ..estimate = usual == null ? null : Duration(seconds: usual);
  }
  // ?screen=recovery imita abrir el enlace del correo de restablecimiento.
  if (q['screen'] == 'recovery') {
    Future<void>.delayed(
      const Duration(milliseconds: 1500),
      () => auth.recoveryEvents.add(null),
    );
  }
  runApp(
    MoneyManagerApp(
      session: SessionController(auth),
      repository: FakeFinance(data),
      movements: FakeMovements(data),
      inbox: FakeInbox(),
      statistics: FakeStatistics(data),
      settings: FakeSettings(),
      workspaces: FakeWorkspaces(),
      backups: FakeBackups(),
      backupFiles: FakeBackupFiles(),
      biometricLock: biometricLock,
      workspaceProtection: WorkspaceProtection(
        gateway: _Allowed(),
        preferences: _MemoryProtection(),
      ),
      theme: ThemeController(
        initial: q['theme'] == 'dark' ? ThemeMode.dark : ThemeMode.light,
        persist: false,
        // ?season=patrio|navidad|verano|none; sin él, la del calendario.
        season: q['season'] ?? ThemeController.seasonAuto,
      ),
    ),
  );
}
