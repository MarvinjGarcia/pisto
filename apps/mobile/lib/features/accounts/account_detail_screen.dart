import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/widgets/screen_title.dart';
import '../categories/category.dart';
import '../movements/movement_groups.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../workspaces/finance_repository.dart';
import 'account_form.dart';
import 'account_style.dart';
import 'account_wallet.dart';

/// Una cuenta por dentro: su tarjeta en grande, qué parte de tu dinero es,
/// accesos para registrar o ver sus movimientos, lo que entró y salió este mes
/// y sus últimos movimientos por día. Se abre al tocar la tarjeta de delante en
/// Inicio.
class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.account,
    this.movements,
    this.onRegister,
    this.onOpenMovements,
    this.clock,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final Account account;
  final MovementRepository? movements;

  /// Registrar un movimiento con esta cuenta ya elegida.
  /// Al volver, la pantalla se actualiza con lo que se haya guardado.
  final Future<void> Function(Account)? onRegister;

  /// Todos los movimientos de esta cuenta, en Movimientos.
  final ValueChanged<Account>? onOpenMovements;
  final DateTime Function()? clock;

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  static const _limit = 20;
  late Account _account = widget.account;
  List<Account> _all = const [];
  Map<String, Category> _categories = const {};
  List<Movement>? _items;
  ({BigInt income, BigInt expense})? _month;
  bool _failed = false, _editing = false;
  int _generation = 0;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final id = widget.workspace.id;
    final movements = widget.movements;
    final now = _now;
    final monthStart = DateTime(now.year, now.month);
    Future<T?> attempt<T>(Future<T> Function() run) async {
      try {
        return await run();
      } catch (_) {
        return null;
      }
    }

    final accountsFuture = attempt(() => widget.finance.accounts(id));
    final categoriesFuture = attempt(() => widget.finance.categories(id));
    final recentFuture = movements == null
        ? Future<MovementPage?>.value()
        : attempt(
            () => movements.movements(id, {
              'limit': '$_limit',
              'offset': '0',
              'includeCancelled': 'false',
              'accountId': _account.id,
            }),
          );
    final monthFuture = movements == null
        ? Future<MovementPage?>.value()
        : attempt(
            () => movements.movements(id, {
              'limit': '1',
              'offset': '0',
              'includeCancelled': 'false',
              'accountId': _account.id,
              'from': monthStart.toUtc().toIso8601String(),
            }),
          );
    final accounts = await accountsFuture;
    final categories = await categoriesFuture;
    final recent = await recentFuture;
    final month = await monthFuture;
    if (!mounted || generation != _generation) return;
    setState(() {
      if (accounts != null) {
        _all = accounts;
        _account =
            accounts.where((a) => a.id == _account.id).firstOrNull ?? _account;
      }
      if (categories != null) {
        _categories = {for (final c in categories) c.id: c};
      }
      _items = recent?.items ?? _items;
      _failed = movements != null && recent == null;
      _month = month == null ? _month : _summaryOf(month);
    });
  }

  ({BigInt income, BigInt expense}) _summaryOf(MovementPage page) {
    final row = page.summary
        .where((s) => s['currency'] == _account.currency)
        .firstOrNull;
    BigInt read(String key) =>
        row == null ? BigInt.zero : BigInt.parse(row[key].toString()).abs();
    return (income: read('income_minor'), expense: read('expense_minor'));
  }

  Future<void> _edit() async {
    if (_editing) return;
    setState(() => _editing = true);
    final saved = await showAccountEditor(
      context,
      workspace: widget.workspace,
      repository: widget.finance,
      account: _account,
    );
    if (!mounted) return;
    setState(() => _editing = false);
    if (saved == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Cuenta guardada.')));
      await _load();
    }
  }

  /// Qué parte de tu dinero (en su moneda) está en esta cuenta: su saldo entre
  /// los saldos positivos de las cuentas que suman al total. Una tarjeta en
  /// negativo es una deuda, no dinero que tengas, y no reparte.
  int? get _share {
    final account = _account;
    if (!account.included || account.balance <= BigInt.zero) return null;
    final total = _all
        .where(
          (a) =>
              !a.archived &&
              a.included &&
              a.currency == account.currency &&
              a.balance > BigInt.zero,
        )
        .fold(BigInt.zero, (sum, a) => sum + a.balance);
    // Si es la única con dinero, «100 %» no dice nada.
    if (total <= account.balance) return null;
    final share = (account.balance * BigInt.from(100) / total).round();
    return share.clamp(0, 100);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = _account;
    final privacy = PrivacyScope.of(context);
    final canWrite = widget.workspace.canWrite && !account.archived;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final share = privacy.hideTotals ? null : _share;
    final items = _items;
    final actions = <Widget>[
      if (canWrite && widget.onRegister != null)
        _Action(
          icon: LucideIcons.plus,
          label: 'Registrar',
          onTap: () async {
            await widget.onRegister!(account);
            if (mounted) await _load();
          },
        ),
      if (widget.onOpenMovements != null)
        _Action(
          icon: LucideIcons.arrowLeftRight,
          label: 'Movimientos',
          onTap: () => widget.onOpenMovements!(account),
        ),
      if (canWrite)
        _Action(
          icon: LucideIcons.pencil,
          label: 'Editar',
          onTap: _editing ? null : _edit,
        ),
    ];
    return PistoRefresh(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        children: [
          ScreenTitle(
            account.name,
            subtitle:
                '${accountKindStyle(account.kind).label} · ${account.currency}',
          ),
          const SizedBox(height: 16),
          SizedBox(
            height:
                206 +
                (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(
                      0,
                      double.infinity,
                    ) *
                    6,
            child: HeroMode(
              enabled: !reduceMotion(context),
              child: Hero(
                tag: 'account-card-${account.id}',
                child: AccountWalletCard(account: account),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (share != null) _Chip(label: '$share % de tu dinero'),
              if (!account.included)
                const _Chip(label: 'Fuera del saldo total'),
              if (account.archived) const _Chip(label: 'Archivada'),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                for (final (index, action) in actions.indexed) ...[
                  if (index > 0) const SizedBox(width: 10),
                  Expanded(child: action),
                ],
              ],
            ),
          ],
          if (_month != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Figure(
                    label: 'Entró en ${formatMonthShort(_now)}.',
                    value: privacy.hideAmounts
                        ? maskedAmount
                        : formatAmount(
                            _month!.income,
                            account.currency,
                            signed: _month!.income > BigInt.zero,
                          ),
                    color: _month!.income > BigInt.zero
                        ? PistoColors.of(context).income
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Figure(
                    label: 'Salió en ${formatMonthShort(_now)}.',
                    value: privacy.hideAmounts
                        ? maskedAmount
                        : formatAmount(
                            -_month!.expense,
                            account.currency,
                            signed: _month!.expense > BigInt.zero,
                          ),
                  ),
                ),
              ],
            ),
          ],
          if (widget.movements != null) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Movimientos',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (widget.onOpenMovements != null &&
                    (items?.length ?? 0) >= _limit)
                  TextButton(
                    onPressed: () => widget.onOpenMovements!(account),
                    child: const Text('Ver todos'),
                  ),
              ],
            ),
            ContentTransition(
              changeKey: items == null,
              child: items == null
                  ? (_failed
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              'No pudimos cargar los movimientos. Desliza hacia abajo para reintentar.',
                              style: muted,
                            ),
                          )
                        : const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: MovementSkeleton(),
                          ))
                  : items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Esta cuenta aún no tiene movimientos.',
                        style: muted,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final group in groupByDay(items)) ...[
                          DayCard(
                            top: true,
                            child: DayHeader(group: group, inCard: true),
                          ),
                          for (final (index, movement) in group.items.indexed)
                            DayCard(
                              divider: index > 0,
                              bottom: index == group.items.length - 1,
                              child: MovementRow(
                                movement: movement,
                                category: movementCategory(
                                  movement,
                                  _categories,
                                ),
                                hideAmount: privacy.hideAmounts,
                                showAccount: false,
                                inset: 14,
                                onTap: widget.onOpenMovements == null
                                    ? () {}
                                    : () => widget.onOpenMovements!(account),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Un acceso de la cuenta: icono en un cuadro blanco y su nombre debajo.
class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, size: 22, color: theme.colorScheme.onSurface),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.color});
  final String label, value;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
