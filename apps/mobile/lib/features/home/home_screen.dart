import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/privacy.dart';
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
import 'home_balance_card.dart';
import 'home_month_summary.dart';
import 'home_spending.dart';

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
    final previousPeriod = _month?.previous;
    final previousRange = previousPeriod == null
        ? null
        : formatRange(
            parseApiDay(previousPeriod.from),
            parseApiDay(previousPeriod.to),
          );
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
    final categoriesById = {for (final c in _categories) c.id: c};
    final activeAccounts = accounts.where((account) => !account.archived);
    final featuredAccounts = [
      ...activeAccounts.where((account) => account.currency == currency),
      ...activeAccounts.where((account) => account.currency != currency),
    ].take(3).toList();
    final showSpending =
        currency != null &&
        (expenseRows.isNotEmpty || dailyTotal > BigInt.zero);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
        children: [
          // El espacio ya se ve en el selector de arriba: aquí solo el saludo.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  greeting,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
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
          const SizedBox(height: 12),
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
              child: HomeBalanceCard(
                currency: currency,
                currencies: codes,
                onCurrency: (code) => setState(() => _currency = code),
                total: totals[currency]!,
                balance: balance,
                hidden: _hidden,
                money: _money,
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
                        previousRange: previousRange,
                        hidden: _hidden,
                      ),
                    ],
                  ),
                ),
              ),
          ],
          if (showSpending)
            StaggeredEntry(
              key: const ValueKey('home-spending'),
              index: 2,
              child: Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionTitle(
                      title: 'Tus gastos',
                      trailing: widget.onOpenStatistics == null
                          ? null
                          : _SectionLink(
                              label: 'Ver análisis',
                              onPressed: widget.onOpenStatistics!,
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
                          : _SectionLink(
                              label: 'Ver todos',
                              onPressed: widget.onOpenMovements!,
                            ),
                    ),
                    const SizedBox(height: 8),
                    for (final (index, movement) in _recent!.items.indexed) ...[
                      if (index > 0) const Divider(indent: 52),
                      MovementRow(
                        movement: movement,
                        hideAmount: _hidden || _privacy.hideAmounts,
                        category: movementCategory(movement, categoriesById),
                        onTap: widget.onOpenMovements ?? () {},
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (accounts.any((a) => !a.archived))
            StaggeredEntry(
              key: const ValueKey('home-accounts'),
              index: 4,
              child: Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SectionTitle(
                      title: 'Cuentas',
                      trailing: widget.onOpenAccounts == null
                          ? null
                          : _SectionLink(
                              label: 'Ver todas',
                              onPressed: widget.onOpenAccounts!,
                            ),
                    ),
                    const SizedBox(height: 8),
                    _AccountsStrip(
                      accounts: featuredAccounts,
                      currency: currency,
                      money: _money,
                      onTap: widget.onOpenAccounts,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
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
      SizedBox(height: 18),
      Skeleton(height: 168, radius: 24),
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

/// «Ver todos ›»: un enlace discreto al final de un título de sección, más
/// ligero que el título para que no compitan.
class _SectionLink extends StatelessWidget {
  const _SectionLink({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton.icon(
      onPressed: onPressed,
      iconAlignment: IconAlignment.end,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.only(left: 8, right: 2),
        textStyle: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.chevron_right, size: 18),
      label: Text(label),
    ),
  );
}

/// Las cuentas principales como tarjetas compactas: con dos o menos se reparten
/// el ancho; con más se desplazan hacia el lado y la siguiente asoma al borde.
class _AccountsStrip extends StatelessWidget {
  const _AccountsStrip({
    required this.accounts,
    required this.currency,
    required this.money,
    required this.onTap,
  });

  final List<Account> accounts;

  /// Moneda que se está viendo: su código solo se repite en las cuentas de otra.
  final String? currency;
  final String Function(BigInt value, String currency) money;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Widget tile(Account account) => _AccountTile(
      account: account,
      currency: currency,
      balance: money(account.balance, account.currency),
      onTap: onTap,
    );
    if (accounts.length <= 2) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, account) in accounts.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              Expanded(child: tile(account)),
            ],
          ],
        ),
      );
    }
    // Con letra grande la tarjeta se ensancha para que el saldo no se encoja.
    final width =
        158 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // El desplazamiento llega hasta el borde de la pantalla, no del margen.
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, account) in accounts.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              SizedBox(width: width, child: tile(account)),
            ],
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.currency,
    required this.balance,
    required this.onTap,
  });

  final Account account;
  final String? currency;
  final String balance;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = accountKindStyle(account.kind);
    final repeatedLabel =
        account.name.trim().toLowerCase() == style.label.toLowerCase();
    // El tipo si aporta algo y la moneda solo si no es la que se está viendo.
    final subtitle = [
      if (!repeatedLabel) style.label,
      if (account.currency != currency) account.currency,
    ].join(' · ');
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AccountDot(
                kind: account.kind,
                icon: account.icon,
                color: account.color,
                size: 34,
              ),
              const SizedBox(height: 12),
              Text(
                account.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              const Spacer(),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  balance,
                  maxLines: 1,
                  softWrap: false,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: account.balance.isNegative
                        ? PistoColors.of(context).negative
                        : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
