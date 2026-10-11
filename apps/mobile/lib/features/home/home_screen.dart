import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/charts/daily_bars.dart';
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
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../movements/movements_preset.dart';
import '../statistics/category_breakdown.dart';
import '../statistics/stat_trio.dart';
import '../statistics/statistics_period.dart';
import '../statistics/statistics_repository.dart';
import '../workspaces/finance_repository.dart';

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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.greeting == null
                      ? widget.workspace.name
                      : 'Hola, ${widget.greeting}',
                  style: theme.textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.workspace.role == 'viewer')
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text('Solo lectura', style: muted),
                ),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Saldo total', style: muted),
                  const SizedBox(height: 2),
                  // La cifra «cuenta» al aparecer o al cambiar de moneda; oculta,
                  // no hay nada que contar. El lector de pantalla oye el valor final.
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
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: balance == null
                            ? const SizedBox.shrink()
                            : _BalanceDelta(
                                change: balance.last - balance.start,
                                currency: currency,
                                hidden: _hidden,
                              ),
                      ),
                      if (codes.length > 1)
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: [
                            for (final code in codes)
                              ButtonSegment(value: code, label: Text(code)),
                          ],
                          selected: {currency},
                          onSelectionChanged: (value) =>
                              setState(() => _currency = value.single),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (balance != null && balance.points.length > 1)
              StaggeredEntry(
                key: const ValueKey('home-trend'),
                index: 1,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Sparkline(
                    values: [for (final p in balance.points) p.balance],
                    caption: 'Saldo de los últimos 30 días',
                    captionAt: (i) =>
                        '${formatWeekday(balance.points[i].period)} · ${_money(balance.points[i].balance, currency)}',
                    semanticLabel:
                        'Tendencia del saldo en 30 días: de ${_money(balance.start, currency)} a ${_money(balance.last, currency)}',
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
                index: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 16),
                    _SectionTitle(
                      title: 'Este mes',
                      trailing: Text(
                        formatRange(monthStart, today),
                        style: muted,
                      ),
                    ),
                    StatTrio(
                      income: monthTotals.income,
                      expense: monthTotals.expense,
                      net: monthTotals.net,
                      currency: currency,
                      previous: previous,
                      hidden: _hidden,
                    ),
                  ],
                ),
              ),
            if (daily.isNotEmpty && dailyTotal > BigInt.zero)
              StaggeredEntry(
                key: const ValueKey('home-daily'),
                index: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    _SectionTitle(
                      title: 'Gasto diario',
                      trailing: Text('Últimos 30 días', style: muted),
                    ),
                    DailyBars(
                      values: [for (final p in daily) p.expense],
                      caption: '${_money(dailyTotal, currency)} en gastos',
                      captionAt: (i) =>
                          '${formatWeekday(daily[i].period)} · ${_money(daily[i].expense, currency)}',
                      semanticLabel:
                          'Gasto diario de los últimos 30 días, ${_money(dailyTotal, currency)} en total',
                    ),
                  ],
                ),
              ),
            if (expenseRows.isNotEmpty)
              StaggeredEntry(
                key: const ValueKey('home-categories'),
                index: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    _SectionTitle(
                      title: 'En qué gastas',
                      trailing: Text('Este mes', style: muted),
                    ),
                    CategoryBreakdown(
                      rows: expenseRows,
                      currency: currency,
                      kind: 'expense',
                      compact: true,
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
          ],
          if (accounts.where((a) => !a.archived).isNotEmpty)
            StaggeredEntry(
              key: const ValueKey('home-accounts'),
              index: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  _SectionTitle(
                    title: 'Cuentas',
                    trailing: widget.onOpenAccounts == null
                        ? null
                        : TextButton(
                            onPressed: widget.onOpenAccounts,
                            child: const Text('Ver todas'),
                          ),
                  ),
                  SizedBox(
                    // Dos líneas de texto más el relleno: crece con el tamaño de fuente.
                    height: 24 + 40 * MediaQuery.textScalerOf(context).scale(1),
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final account in accounts.where(
                          (a) => !a.archived,
                        ))
                          _AccountCard(
                            name: account.name,
                            balance: _money(account.balance, account.currency),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (_recent != null && _recent!.items.isNotEmpty)
            StaggeredEntry(
              key: const ValueKey('home-recent'),
              index: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  _SectionTitle(
                    title: 'Últimos movimientos',
                    trailing: widget.onOpenMovements == null
                        ? null
                        : TextButton(
                            onPressed: widget.onOpenMovements,
                            child: const Text('Ver todos'),
                          ),
                  ),
                  for (final movement in _recent!.items)
                    MovementRow(
                      movement: movement,
                      // En Inicio, ocultar saldos y totales oculta también estos importes.
                      hideAmount: _hidden || _privacy.hideAmounts,
                      category: _categories
                          .where((c) => c.id == movement.data['category_id'])
                          .firstOrNull,
                      onTap: widget.onOpenMovements ?? () {},
                    ),
                ],
              ),
            ),
        ],
      ),
    );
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
      children: [
        Expanded(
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

class _BalanceDelta extends StatelessWidget {
  const _BalanceDelta({
    required this.change,
    required this.currency,
    required this.hidden,
  });
  final BigInt change;
  final String currency;
  final bool hidden;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final up = change > BigInt.zero;
    final flat = change == BigInt.zero;
    final text = flat
        ? 'Sin cambios en 30 días'
        : '${up ? '↑' : '↓'} ${hidden ? '••••' : formatAmount(change.abs(), currency)} en 30 días';
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: up && !hidden ? PistoColors.of(context).income : null,
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.name, required this.balance});
  final String name, balance;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: const BoxConstraints(minWidth: 132, maxWidth: 200),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            balance,
            maxLines: 1,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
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
