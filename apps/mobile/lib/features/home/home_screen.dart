import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/charts/sparkline.dart';
import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/privacy.dart';
import '../../core/motion/count_up.dart';
import '../../core/motion/skeleton.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../categories/category.dart';
import '../accounts/account_style.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../movements/movements_preset.dart';
import '../statistics/statistics_period.dart';
import '../statistics/statistics_repository.dart';
import '../workspaces/finance_repository.dart';
import 'home_month_summary.dart';
import 'home_spending.dart';
import 'home_category.dart';

/// Inicio: saldo total y su tendencia, cómo va el mes, el gasto de los últimos
/// 30 días, en qué se gasta, las cuentas y los últimos movimientos.
///
/// Solo las cuentas son imprescindibles: si una gráfica falla, el resto sigue
/// visible y se ofrece reintentar.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.workspace,
    required this.finance,
    this.statistics,
    this.movements,
    this.greeting,
    this.onOpenMovements,
    this.onOpenAccounts,
    this.onOpenStatistics,
    this.onOpenPreset,
    this.clock,
    this.refresh,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final StatisticsRepository? statistics;
  final MovementRepository? movements;

  /// Nombre con que se saluda; sin él se muestra el del espacio.
  final String? greeting;
  final VoidCallback? onOpenMovements, onOpenAccounts;
  final VoidCallback? onOpenStatistics;
  final ValueChanged<MovementsPreset>? onOpenPreset;
  final DateTime Function()? clock;

  /// Avisa de que los datos pudieron cambiar: la pantalla se actualiza sin
  /// vaciarse ni perder lo que se estaba viendo.
  final Listenable? refresh;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Account>? _accounts;
  List<Category> _categories = const [];
  Statistics? _month, _days;
  BalanceSeries? _balance;
  MovementPage? _recent;
  String? _currency, _error;
  bool _loading = true, _partial = false;
  late PrivacyController _privacy;
  int _generation = 0;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  /// Saldos y totales ocultos (el ojo de esta pantalla y Configuración › Privacidad).
  bool get _hidden => _privacy.hideTotals;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_onRefresh);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Se vuelve a pintar cuando cambia lo que se oculta.
    _privacy = PrivacyScope.of(context);
  }

  @override
  void didUpdateWidget(covariant HomeScreen old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) {
      old.refresh?.removeListener(_onRefresh);
      widget.refresh?.addListener(_onRefresh);
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_onRefresh);
    _generation++;
    super.dispose();
  }

  void _onRefresh() {
    if (mounted) _load(silent: true);
  }

  Future<T?> _try<T>(Future<T> Function() load) async {
    try {
      return await load();
    } catch (_) {
      return null;
    }
  }

  /// [silent]: actualización en segundo plano; si falla se conserva lo que ya hay.
  Future<void> _load({bool silent = false}) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      if (!silent) _error = null;
    });
    final id = widget.workspace.id;
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(today.year, today.month);
    final thirtyDays = DateTime(today.year, today.month, today.day - 29);
    final statistics = widget.statistics;
    final movements = widget.movements;
    // Todo se pide a la vez; solo las cuentas pueden hacer fallar la pantalla.
    final accountsFuture = widget.finance.accounts(id);
    final categoriesFuture = _try(() => widget.finance.categories(id));
    final monthFuture = statistics == null
        ? Future<Statistics?>.value()
        : _try(
            () => statistics.statistics(id, {
              'from': apiDate(monthStart),
              'to': apiDate(today),
              'granularity': 'month',
              'compare': 'previous',
            }),
          );
    final daysFuture = statistics == null
        ? Future<Statistics?>.value()
        : _try(
            () => statistics.statistics(id, {
              'from': apiDate(thirtyDays),
              'to': apiDate(today),
              'granularity': 'day',
            }),
          );
    final balanceFuture = statistics == null
        ? Future<BalanceSeries?>.value()
        : _try(
            () => statistics.balanceSeries(id, {
              'from': apiDate(thirtyDays),
              'to': apiDate(today),
              'granularity': 'day',
            }),
          );
    final recentFuture = movements == null
        ? Future<MovementPage?>.value()
        : _try(
            () => movements.movements(id, {
              'limit': '5',
              'offset': '0',
              'includeCancelled': 'false',
            }),
          );
    try {
      final accounts = await accountsFuture;
      final categories = await categoriesFuture;
      final month = await monthFuture;
      final days = await daysFuture;
      final balance = await balanceFuture;
      final recent = await recentFuture;
      if (!mounted || generation != _generation) return;
      setState(() {
        _accounts = accounts;
        _categories = categories ?? const [];
        _month = month;
        _days = days;
        _balance = balance;
        _recent = recent;
        _partial =
            statistics != null &&
            (month == null || days == null || balance == null);
        final codes = accountTotals(accounts).keys.toList()..sort();
        if (!codes.contains(_currency)) {
          _currency = codes.contains(widget.workspace.currency)
              ? widget.workspace.currency
              : codes.firstOrNull;
        }
      });
    } catch (error) {
      if (mounted &&
          generation == _generation &&
          !(silent && _accounts != null)) {
        setState(
          () => _error = error is ApiException ? error.message : 'No pudimos cargar los saldos. Revisa tu conexión e inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  String _money(BigInt value, String currency, {bool signed = false}) =>
      _privacy.total(value, currency, signed: signed);

  @override
  Widget build(BuildContext context) {
    if (_loading && _accounts == null) return const _HomeSkeleton();
    if (_error != null || _accounts == null) {
      return Center(
        child: ErrorPanel(
          message: _error ?? 'No pudimos cargar los saldos.',
          retry: _load,
        ),
      );
    }
    final accounts = _accounts!;
    final theme = Theme.of(context);
    final totals = accountTotals(accounts);
    final codes = totals.keys.toList()..sort();
    final currency = _currency;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(today.year, today.month);
    final monthTotals = currency == null ? null : _month?.totalsFor(currency);
    final previous = currency == null
        ? null
        : _month?.previous?.totalsFor(currency);
    final daily = currency == null
        ? const <SeriesPoint>[]
        : (_days?.seriesFor(currency) ?? const <SeriesPoint>[]);
    final dailyTotal = daily.fold(BigInt.zero, (sum, p) => sum + p.expense);
    final balance = currency == null ? null : _balance?.of(currency);
    final expenseRows = currency == null
        ? const <CategoryTotal>[]
        : (_month?.categoriesFor(currency, 'expense') ??
              const <CategoryTotal>[]);
    final greeting = _greeting(now, widget.greeting ?? widget.workspace.name);
    final activeAccounts = accounts.where((account) => !account.archived);
    final featuredAccounts = [
      ...activeAccounts.where((account) => account.currency == currency),
      ...activeAccounts.where((account) => account.currency != currency),
    ].take(3).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (widget.greeting != null) ...[
                      const SizedBox(height: 2),
                      Text(widget.workspace.name, style: muted),
                    ],
                  ],
                ),
              ),
              if (widget.workspace.role == 'viewer')
                Text('Solo lectura', style: muted),
              if (_privacy.enabled)
                IconButton(
                  tooltip: _hidden ? 'Mostrar saldos' : 'Ocultar saldos',
                  onPressed: _privacy.toggleTotals,
                  icon: Icon(
                    _hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (currency == null)
            StaggeredEntry(
              key: const ValueKey('home-none'),
              index: 0,
              child: _NoAccounts(onOpenAccounts: widget.onOpenAccounts),
            )
          else ...[
            StaggeredEntry(
              key: const ValueKey('home-balance'),
              index: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.alphaBlend(
                        theme.colorScheme.primary.withValues(alpha: .11),
                        theme.colorScheme.surfaceContainerLow,
                      ),
                      Color.alphaBlend(
                        theme.colorScheme.tertiary.withValues(alpha: .06),
                        theme.colorScheme.surfaceContainerLow,
                      ),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: .12),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Saldo total', style: muted)),
                        if (codes.length > 1)
                          PopupMenuButton<String>(
                            tooltip: 'Cambiar moneda',
                            initialValue: currency,
                            onSelected: (code) =>
                                setState(() => _currency = code),
                            itemBuilder: (_) => [
                              for (final code in codes)
                                PopupMenuItem(value: code, child: Text(code)),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    currency,
                                    style: theme.textTheme.labelMedium,
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.expand_more, size: 18),
                                ],
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              currency,
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                      ],
                    ),
                    CountUp(
                      key: ValueKey('home-count:$currency'),
                      value: totals[currency]!,
                      enabled: !_hidden,
                      builder: (context, shown) => _HeroAmount(
                        minor: totals[currency]!,
                        shown: shown,
                        currency: currency,
                        hidden: _hidden,
                      ),
                    ),
                    if (balance != null && balance.points.length > 1) ...[
                      const SizedBox(height: 16),
                      Sparkline(
                        height: 40,
                        values: [
                          for (final point in balance.points) point.balance,
                        ],
                        caption: _balanceCaption(
                          balance.last - balance.start,
                          currency,
                        ),
                        captionAt: (i) =>
                            '${formatWeekday(balance.points[i].period)} · ${_money(balance.points[i].balance, currency)}',
                        semanticLabel:
                            'Tendencia del saldo en 30 días: de ${_money(balance.start, currency)} a ${_money(balance.last, currency)}',
                      ),
                    ] else if (balance != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _balanceCaption(
                            balance.last - balance.start,
                            currency,
                          ),
                          style: muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_partial)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'No pudimos cargar todas las gráficas.',
                        style: muted,
                      ),
                    ),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            if (monthTotals != null)
              StaggeredEntry(
                key: const ValueKey('home-month'),
                index: 1,
                child: Padding(
                  padding: const EdgeInsets.only(top: 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SectionTitle(
                        title: 'Este mes',
                        trailing: Text(
                          formatRange(monthStart, today),
                          style: muted,
                        ),
                      ),
                      HomeMonthSummary(
                        totals: monthTotals,
                        previous: previous,
                        hidden: _hidden,
                      ),
                    ],
                  ),
                ),
              ),
          ],
          if (accounts.any((a) => !a.archived))
            StaggeredEntry(
              key: const ValueKey('home-accounts'),
              index: 2,
              child: Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionTitle(
                      title: 'Cuentas',
                      trailing: widget.onOpenAccounts == null
                          ? null
                          : TextButton(
                              onPressed: widget.onOpenAccounts,
                              child: const Text('Ver todas'),
                            ),
                    ),
                    const SizedBox(height: 8),
                    _AccountsCard(
                      accounts: featuredAccounts,
                      money: _money,
                      onTap: widget.onOpenAccounts,
                    ),
                  ],
                ),
              ),
            ),
          if (_recent != null && _recent!.items.isNotEmpty)
            StaggeredEntry(
              key: const ValueKey('home-recent'),
              index: 3,
              child: Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionTitle(
                      title: 'Últimos movimientos',
                      trailing: widget.onOpenMovements == null
                          ? null
                          : TextButton(
                              onPressed: widget.onOpenMovements,
                              child: const Text('Ver todos'),
                            ),
                    ),
                    const SizedBox(height: 8),
                    for (final (index, movement) in _recent!.items.indexed) ...[
                      if (index > 0) const Divider(indent: 52),
                      MovementRow(
                        movement: movement,
                        hideAmount: _hidden || _privacy.hideAmounts,
                        category: homeCategory(
                          category: _categories
                              .where(
                                (c) => c.id == movement.data['category_id'],
                              )
                              .firstOrNull,
                          name:
                              movement.data['category_name'] as String? ??
                              'Sin categoría',
                          kind: movement.kind,
                          id: movement.data['category_id'] as String?,
                        ),
                        onTap: widget.onOpenMovements ?? () {},
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (currency != null &&
              (expenseRows.isNotEmpty || dailyTotal > BigInt.zero))
            StaggeredEntry(
              key: const ValueKey('home-spending'),
              index: 4,
              child: Padding(
                padding: const EdgeInsets.only(top: 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionTitle(
                      title: 'Tus gastos',
                      trailing: widget.onOpenStatistics == null
                          ? null
                          : TextButton(
                              onPressed: widget.onOpenStatistics,
                              child: const Text('Ver análisis'),
                            ),
                    ),
                    HomeSpending(
                      compact: true,
                      dailyAvailable: _days != null,
                      categoriesAvailable: _month != null,
                      onRetry: _load,
                      rows: expenseRows,
                      categories: _categories,
                      daily: daily,
                      currency: currency,
                      hidden: _hidden,
                      onSelect: widget.onOpenPreset == null
                          ? null
                          : (row) => widget.onOpenPreset!(
                              MovementsPreset(
                                kind: 'expense',
                                categoryId: row.id,
                                from: monthStart,
                                to: today,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _balanceCaption(BigInt change, String currency) {
    if (change == BigInt.zero) return 'Sin cambios en 30 días';
    return '${change > BigInt.zero ? '↑' : '↓'} ${_hidden ? '••••' : formatAmount(change.abs(), currency)} en 30 días';
  }

  String _greeting(DateTime now, String name) {
    final part = now.hour < 12
        ? 'Buenos días'
        : now.hour < 18
        ? 'Buenas tardes'
        : 'Buenas noches';
    return '$part, $name';
  }
}

/// Forma de Inicio mientras llegan los datos: saludo, saldo, gráfica y bloques.
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();
  @override
  Widget build(BuildContext context) => const SkeletonPage(
    label: 'Cargando tu resumen…',
    children: [
      Skeleton(width: 140, height: 18),
      SizedBox(height: 22),
      Skeleton(width: 80, height: 12),
      SizedBox(height: 10),
      Skeleton(width: 230, height: 46, radius: 10),
      SizedBox(height: 12),
      Skeleton(width: 150, height: 14),
      SizedBox(height: 16),
      Skeleton(height: 56, radius: 12),
      SizedBox(height: 28),
      Skeleton(width: 90, height: 16),
      SizedBox(height: 12),
      Row(
        children: [
          Expanded(child: Skeleton(height: 64, radius: 14)),
          SizedBox(width: 10),
          Expanded(child: Skeleton(height: 64, radius: 14)),
        ],
      ),
      SizedBox(height: 28),
      Skeleton(width: 110, height: 16),
      SizedBox(height: 12),
      Skeleton(height: 96, radius: 12),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        if (trailing != null) Flexible(child: trailing!),
      ],
    ),
  );
}

/// El saldo grande: símbolo y decimales en tono suave, cifra en negrita.
class _HeroAmount extends StatelessWidget {
  const _HeroAmount({
    required this.minor,
    required this.shown,
    required this.currency,
    required this.hidden,
  });

  /// Saldo real (lo que oye el lector de pantalla) y el que se dibuja ahora
  /// (parcial mientras la cifra «cuenta»).
  final BigInt minor, shown;
  final String currency;
  final bool hidden;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.colorScheme.onSurfaceVariant;
    final symbol = currencySymbol(currency);
    final text = formatAmount(shown.abs(), currency);
    final dot = text.lastIndexOf('.');
    final units = text.substring(0, dot).substring(symbol.length).trim();
    final cents = text.substring(dot);
    final negative = minor.isNegative && !hidden;
    return Semantics(
      label: hidden
          ? 'Saldo total oculto'
          : 'Saldo total ${formatAmount(minor, currency)}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: negative ? '−$symbol ' : '$symbol ',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: negative ? PistoColors.of(context).negative : soft,
                ),
              ),
              TextSpan(
                text: hidden ? '••••••' : units,
                style: TextStyle(
                  fontSize: 46,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                  color: negative ? PistoColors.of(context).negative : null,
                ),
              ),
              if (!hidden)
                TextSpan(
                  text: cents,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: soft,
                  ),
                ),
            ],
          ),
          maxLines: 1,
        ),
      ),
    );
  }
}

class _AccountsCard extends StatelessWidget {
  const _AccountsCard({
    required this.accounts,
    required this.money,
    required this.onTap,
  });

  final List<Account> accounts;
  final String Function(BigInt value, String currency) money;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (index, account) in accounts.indexed) ...[
            if (index > 0)
              Divider(
                height: 1,
                indent: 66,
                color: theme.colorScheme.outlineVariant,
              ),
            _AccountRow(
              account: account,
              balance: money(account.balance, account.currency),
              onTap: onTap,
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.balance,
    required this.onTap,
  });

  final Account account;
  final String balance;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = accountKindStyle(account.kind);
    final repeatedLabel =
        account.name.trim().toLowerCase() == style.label.toLowerCase();
    final subtitle = repeatedLabel
        ? account.currency
        : '${style.label} · ${account.currency}';
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;

    Widget details({required bool showBalance}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          account.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (showBalance) ...[
          const SizedBox(height: 8),
          _AccountBalance(account: account, balance: balance),
        ],
      ],
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: largeText
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            AccountDot(
              kind: account.kind,
              icon: account.icon,
              color: account.color,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(child: details(showBalance: largeText)),
            if (!largeText) ...[
              const SizedBox(width: 12),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _AccountBalance(account: account, balance: balance),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AccountBalance extends StatelessWidget {
  const _AccountBalance({required this.account, required this.balance});

  final Account account;
  final String balance;

  @override
  Widget build(BuildContext context) => Text(
    balance,
    maxLines: 1,
    overflow: TextOverflow.fade,
    softWrap: false,
    textAlign: TextAlign.end,
    style: Theme.of(context).textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: account.balance.isNegative
          ? PistoColors.of(context).negative
          : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

class _NoAccounts extends StatelessWidget {
  const _NoAccounts({this.onOpenAccounts});
  final VoidCallback? onOpenAccounts;
  @override
  Widget build(BuildContext context) => EmptyState(
    title: 'Aún no tienes cuentas en este espacio.',
    message: 'Crea tu primera cuenta (efectivo, banco o tarjeta) y empieza a registrar tu dinero.',
    actionLabel: onOpenAccounts == null ? null : 'Ir a Cuentas',
    onAction: onOpenAccounts,
  );
}
