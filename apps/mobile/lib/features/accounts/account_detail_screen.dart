import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/api/api_client.dart';
import '../../core/motion/content_transition.dart';
import '../../core/privacy.dart';
import '../../core/theme/pisto_theme.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/archive_confirmation.dart';
import '../../core/widgets/detail_page.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/widgets/row_card.dart';
import '../categories/category.dart';
import '../movements/movement_actions.dart';
import '../movements/movement_groups.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../workspaces/finance_repository.dart';
import 'account_form.dart';
import 'account_front_card.dart';
import 'account_style.dart';
import '../../core/widgets/pressable.dart';

/// Una cuenta por dentro: su tarjeta en grande, qué parte de tu dinero es,
/// accesos para registrar o editarla, lo que entró y salió este mes y sus últimos
/// movimientos por día, que abren su recibo aquí mismo. También se archiva y se
/// restaura desde aquí. Es la misma desde la Billetera y desde Cuentas.
class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.account,
    this.movements,
    this.onRegister,
    this.onTransfer,
    this.onOpenMovements,
    this.onAnalyze,
    this.onChanged,
    this.onRecorded,
    this.usage,
    this.clock,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final Account account;
  final MovementRepository? movements;

  /// Registrar un movimiento con esta cuenta ya elegida.
  /// Al volver, la pantalla se actualiza con lo que se haya guardado.
  final Future<void> Function(Account)? onRegister;

  /// Una transferencia que sale de esta cuenta; al volver se actualiza.
  final Future<void> Function(Account)? onTransfer;

  /// Todos los movimientos de esta cuenta, en Movimientos.
  final ValueChanged<Account>? onOpenMovements;

  /// Estadísticas de solo esta cuenta.
  final ValueChanged<Account>? onAnalyze;

  /// La cuenta cambió aquí, o pudo cambiar.
  final VoidCallback? onChanged;

  /// Se registró un movimiento al repetir otro.
  final VoidCallback? onRecorded;
  final UsageStore? usage;
  final DateTime Function()? clock;

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen>
    with MovementActions {
  static const _limit = 20;
  late Account _account = widget.account;
  List<Account> _all = const [];
  Map<String, Category> _categories = const {};
  List<Movement>? _items;
  MoneyFlow? _month;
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
      _month = month == null ? _month : month.flowIn(_account.currency);
    });
  }

  Future<void> _edit() async {
    if (_editing) return;
    setState(() => _editing = true);
    final saved = await showAccountEditor(
      context,
      workspace: widget.workspace,
      repository: widget.finance,
      account: _account,
      usage: widget.usage,
    );
    if (!mounted) return;
    setState(() => _editing = false);
    if (saved == false) return;
    if (saved == true) toast('Cuenta guardada.');
    await _changed();
  }

  // -------------------------------------------------------------- archivar

  /// Lo que pasa con su saldo: sigue sumando al total aunque ya no se vea.
  String get _archiveNote {
    final account = _account;
    const kept = 'Se conserva su historial y deja de ofrecerse al registrar.';
    if (!account.included || account.balance == BigInt.zero) return kept;
    final privacy = PrivacyScope.of(context);
    return privacy.hideTotals
        ? '$kept Su saldo seguirá contando en tu total.'
        : '$kept Su saldo de ${privacy.total(account.balance, account.currency)} seguirá contando en tu total.';
  }

  Future<void> _archive() async {
    if (_editing) return;
    if (!await confirmArchive(
          context,
          name: _account.name,
          resource: 'cuenta',
          note: _archiveNote,
        ) ||
        !mounted) {
      return;
    }
    await _setArchived(true);
  }

  /// También desde el «Deshacer» del aviso, que sigue ahí al salir de la cuenta.
  Future<void> _setArchived(bool archived) async {
    if (_editing) return;
    if (mounted) setState(() => _editing = true);
    SnackBar notice;
    try {
      final saved = await widget.finance.archiveAccount(
        widget.workspace.id,
        _account.id,
        archived,
      );
      _account = saved;
      notice = SnackBar(
        content: Text(archived ? 'Cuenta archivada.' : 'Cuenta restaurada.'),
        duration: Duration(seconds: archived ? 6 : 4),
        // Con un botón, Flutter lo dejaría puesto hasta que se tocara.
        persist: false,
        action: archived
            ? SnackBarAction(
                label: 'Deshacer',
                onPressed: () => _setArchived(false),
              )
            : null,
      );
    } catch (error) {
      notice = SnackBar(
        content: Text(
          error is ApiException
              ? error.message
              : 'No pudimos ${archived ? 'archivarla' : 'restaurarla'}. Inténtalo de nuevo.',
        ),
      );
    }
    _editing = false;
    if (mounted) setState(() {});
    showNotice(notice);
    // Aunque fallara: el servidor pudo archivarla.
    await _changed();
  }

  // ----------------------------------------------------------- movimientos

  @override
  Workspace get receiptWorkspace => widget.workspace;
  @override
  FinanceRepository get receiptFinance => widget.finance;
  @override
  MovementRepository? get receiptMovements => widget.movements;
  @override
  UsageStore? get receiptUsage => widget.usage;
  @override
  List<Account> get receiptAccounts => _all.isEmpty ? [_account] : _all;
  @override
  Map<String, Category> get receiptCategories => _categories;
  @override
  String get flightScope => 'account';
  @override
  VoidCallback? get onMovementRecorded => widget.onRecorded;
  @override
  Future<void> movementChanged() => _changed();

  /// Algo cambió, o pudo cambiar: se avisa aunque ya se haya salido de aquí.
  Future<void> _changed() async {
    widget.onChanged?.call();
    if (mounted) await _load();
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
    final large = largeText(context);
    // Qué es y cuánto pesa; «Otra» no dice nada de ella.
    final footer = [
      if (account.kind != 'other') accountKindStyle(account.kind).short,
      if (share != null) '$share % de todo tu dinero',
    ].join(' · ');
    final figures = _month == null
        ? null
        : [
            _Figure(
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
            _Figure(
              label: 'Salió en ${formatMonthShort(_now)}.',
              value: privacy.hideAmounts
                  ? maskedAmount
                  : formatAmount(
                      -_month!.expense,
                      account.currency,
                      signed: _month!.expense > BigInt.zero,
                    ),
            ),
          ];
    final items = _items;
    // Se puede transferir si hay otra cuenta abierta en la misma moneda.
    final canTransfer = _all.any(
      (a) =>
          a.id != account.id && !a.archived && a.currency == account.currency,
    );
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
      if (canWrite && canTransfer && widget.onTransfer != null)
        _Action(
          icon: LucideIcons.arrowLeftRight,
          label: 'Transferir',
          onTap: () async {
            await widget.onTransfer!(account);
            if (mounted) await _load();
          },
        ),
      if (canWrite)
        _Action(
          icon: LucideIcons.pencil,
          label: 'Editar',
          onTap: _editing ? null : _edit,
        ),
      if (widget.onAnalyze != null)
        _Action(
          icon: LucideIcons.chartColumn,
          label: 'Análisis',
          onTap: () => widget.onAnalyze!(account),
        )
      else if (widget.onOpenMovements != null)
        _Action(
          icon: LucideIcons.list,
          label: 'Movimientos',
          onTap: () => widget.onOpenMovements!(account),
        ),
    ];
    return PistoRefresh(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        children: [
          DetailHeader(
            title: 'Cuenta',
            barTitle: account.name,
            menu: [
              if (widget.onOpenMovements != null)
                (
                  'Ver todos sus movimientos',
                  () => widget.onOpenMovements!(account),
                ),
              if (canWrite && !_editing) ...[
                ('Editar cuenta', _edit),
                ('Archivar cuenta', _archive),
              ],
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height:
                200 +
                (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(
                      0,
                      double.infinity,
                    ) *
                    8,
            child: AccountCardFlight(
              id: account.id,
              child: AccountFrontCard(
                account: account,
                footer: footer.isEmpty ? null : footer,
                nameLines: large ? 2 : 1,
                // Su sitio es del nombre; el símbolo ya va con el saldo.
                showCurrency: !large,
              ),
            ),
          ),
          // Si no suma al total, ya lo dice la tarjeta junto al saldo.
          if (account.archived) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const DetailChip('Archivada'),
                if (widget.workspace.canWrite)
                  FilledButton.icon(
                    style: compactButtonStyle,
                    onPressed: _editing ? null : () => _setArchived(false),
                    icon: const Icon(LucideIcons.archiveRestore, size: 18),
                    label: const Text('Restaurar cuenta'),
                  ),
              ],
            ),
          ],
          if (actions.isNotEmpty) ...[
            SizedBox(height: account.archived ? 16 : 28),
            // Con letra grande no caben cuatro en fila sin cortar su nombre.
            if (large)
              Wrap(spacing: 20, runSpacing: 8, children: actions)
            else
              Row(
                children: [
                  for (final (index, action) in actions.indexed) ...[
                    if (index > 0) const SizedBox(width: 10),
                    Expanded(child: action),
                  ],
                ],
              ),
          ],
          if (figures != null) ...[
            const SizedBox(height: 20),
            if (large)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: figures,
              )
            else
              Row(
                spacing: 16,
                children: [for (final f in figures) Expanded(child: f)],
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
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (widget.onOpenMovements != null &&
                    (items?.length ?? 0) >= _limit)
                  TextButton(
                    onPressed: () => widget.onOpenMovements!(account),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.underline,
                      ),
                    ),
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
                                flightId: flightOf(movement),
                                onTap: () => openReceipt(movement),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
          if (canWrite) ...[
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: _editing ? null : _archive,
                icon: const Icon(LucideIcons.archive, size: 18),
                label: const Text('Archivar cuenta'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Un acceso de la cuenta: icono en un cuadro blanco y su nombre debajo (al lado,
/// con letra grande).
class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final large = largeText(context);
    final children = [
      Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(icon, size: 22, color: theme.colorScheme.onSurface),
      ),
      const SizedBox(width: 10, height: 6),
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    ];
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Sinks(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: large
                ? Row(mainAxisSize: MainAxisSize.min, children: children)
                : Column(children: children),
          ),
        ),
      ),
    );
  }
}

/// Lo que entró o salió en el mes, directo sobre el papel.
class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.color});
  final String label, value;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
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
    );
  }
}
