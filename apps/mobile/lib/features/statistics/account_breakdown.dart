import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/motion/skeleton.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/widgets/tinted_dot.dart';
import '../accounts/account_style.dart';
import '../workspaces/finance_repository.dart';
import 'ranked_row.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';

/// Lo que entró y salió por cada cuenta. Lo guarda la pantalla para que pasar a
/// «Por categoría» y volver no lo pida otra vez.
class AccountTotals extends ChangeNotifier {
  Object? _asked, _period;
  Map<String, CurrencyTotals?> _values = const {};
  bool _failed = false, _disposed = false;

  /// Hay datos de [period] (o los hubo y se están actualizando).
  bool has(Object period) => _values.isNotEmpty && _period == period;
  bool get failed => _failed;
  CurrencyTotals? of(Account account) => _values[account.id];

  /// Pide lo de [period] si no se pidió ya con el mismo [version]. Lo de otro
  /// periodo se borra: no se enseña bajo un título que no es el suyo.
  Future<void> load(
    Object period, {
    required Object version,
    required List<Account> accounts,
    required Future<Statistics> Function(Account account) fetch,
    bool retry = false,
  }) async {
    final key = (period, version);
    if (_asked == key && !retry) return;
    _asked = key;
    _failed = false;
    if (_period != period) _values = const {};
    _period = period;
    try {
      final reports = await Future.wait(accounts.map(fetch));
      if (_disposed || _asked != key) return;
      _values = {
        for (final (i, account) in accounts.indexed)
          account.id: reports[i].totalsFor(account.currency),
      };
    } catch (_) {
      if (_disposed || _asked != key) return;
      _failed = true;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// De qué cuentas salió (o a cuáles entró) el dinero del periodo, de mayor a
/// menor. Se pide al abrirlo: un informe por cuenta, el mismo que el del periodo
/// (mismas reglas y zona horaria), así que las partes suman el total. Trae los
/// gastos y los ingresos, y pasar de unos a otros no pide nada.
///
/// Las cuentas archivadas también cuentan: su dinero está en el total.
class AccountBreakdown extends StatefulWidget {
  const AccountBreakdown({
    super.key,
    required this.repository,
    required this.workspace,
    required this.accounts,
    required this.currency,
    required this.kind,
    required this.range,
    required this.total,
    required this.report,
    required this.store,
    this.hidden = false,
    this.onOpen,
  });
  final StatisticsRepository repository;
  final String workspace;

  /// Todas las cuentas; solo se usan las de [currency].
  final List<Account> accounts;
  final String currency;

  /// `expense` o `income`.
  final String kind;
  final StatsRange range;

  /// Lo que suma el periodo, para lo que no sea de ninguna de [accounts].
  final BigInt total;

  /// El informe que se está viendo: con uno nuevo se vuelve a pedir.
  final Statistics report;
  final AccountTotals store;
  final bool hidden;
  final ValueChanged<Account>? onOpen;

  @override
  State<AccountBreakdown> createState() => _AccountBreakdownState();
}

class _AccountBreakdownState extends State<AccountBreakdown> {
  /// Las cuentas ya se dibujaron con lo de este periodo. Al llegar (la primera
  /// vez, o tras la espera de otro periodo) entran una tras otra; si luego
  /// cambian de sitio o de cifra, ya no.
  bool _listed = false;

  List<Account> get _accounts => [
    for (final a in widget.accounts)
      if (a.currency == widget.currency) a,
  ];

  /// Lo que identifica unos datos que se pueden seguir viendo mientras llegan los
  /// nuevos: el mismo periodo y las mismas cuentas.
  Object get _period => Object.hashAll([
    widget.workspace,
    widget.currency,
    widget.range,
    for (final a in _accounts) a.id,
  ]);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AccountBreakdown old) {
    super.didUpdateWidget(old);
    _load();
  }

  void _load({bool retry = false}) {
    widget.store.load(
      _period,
      version: widget.report,
      accounts: _accounts,
      retry: retry,
      fetch: (account) => widget.repository.statistics(widget.workspace, {
        'from': apiDate(widget.range.from),
        'to': apiDate(widget.range.to),
        'granularity': 'month',
        'accountId': account.id,
      }),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => _rows(context),
  );

  Widget _rows(BuildContext context) {
    final theme = Theme.of(context);
    final store = widget.store;
    if (!store.has(_period)) {
      _listed = false;
      if (!store.failed) return const _Waiting();
      return Row(
        children: [
          Expanded(
            child: Text(
              'No pudimos cargar las cuentas.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              _load(retry: true);
              setState(() {});
            },
            child: const Text('Reintentar'),
          ),
        ],
      );
    }
    final income = widget.kind == 'income';
    BigInt of(Account account) {
      final totals = store.of(account);
      if (totals == null) return BigInt.zero;
      return income ? totals.income : totals.expense;
    }

    final rows = [
      for (final account in _accounts)
        if (of(account) > BigInt.zero) (account, of(account)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final known = rows.fold(BigInt.zero, (sum, row) => sum + row.$2);
    final rest = widget.total - known;
    final amounts = [
      for (final row in rows) row.$2,
      if (rest > BigInt.zero) rest,
    ];
    final whole = amounts.fold(BigInt.zero, (sum, amount) => sum + amount);
    final shares = wholePercents(amounts);
    String money(BigInt value) =>
        widget.hidden ? '••••' : formatAmount(value, widget.currency);
    final entering = !_listed;
    _listed = true;
    return Column(
      children: [
        for (final (index, (account, amount)) in rows.indexed)
          StaggeredEntry(
            index: index,
            enabled: entering,
            child: RankedRow(
              leading: AccountDot(
                kind: account.kind,
                icon: account.icon,
                color: account.color,
              ),
              name: account.archived
                  ? '${account.name} (archivada)'
                  : account.name,
              amount: money(amount),
              share: formatShare(shares[index], amount),
              ratio: chartRatio('$amount', whole),
              color: TintedDot.accent(
                accountDisplayColor(account.kind, account.color),
                theme.brightness,
              ),
              onTap: widget.onOpen == null
                  ? null
                  : () => widget.onOpen!(account),
            ),
          ),
        if (rest > BigInt.zero)
          StaggeredEntry(
            index: rows.length,
            enabled: entering,
            child: RankedRow(
              leading: const AccountDot(kind: 'other'),
              name: 'Otras cuentas',
              amount: money(rest),
              share: formatShare(shares.last, rest),
              ratio: chartRatio('$rest', whole),
              color: theme.colorScheme.outline,
            ),
          ),
      ],
    );
  }
}

/// La forma de las cuentas mientras llegan.
class _Waiting extends StatelessWidget {
  const _Waiting();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando cuentas…',
    child: Column(
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const Skeleton(width: 40, height: 40, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Skeleton(width: 120.0 - i * 18, height: 13),
                      const SizedBox(height: 9),
                      const Skeleton(height: 5, radius: 3),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
