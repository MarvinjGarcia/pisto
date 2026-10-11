import 'package:flutter/material.dart';

import '../../core/motion/content_transition.dart';

import '../../core/api/api_client.dart';
import '../../core/charts/chart_format.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../movements/movements_preset.dart';
import '../workspaces/finance_repository.dart';
import 'category_breakdown.dart';
import 'flow_bars.dart';
import 'stat_trio.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
    this.onOpenMovements,
    this.clock,
    this.refresh,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final StatisticsRepository repository;

  /// Lleva a Movimientos con los filtros de una categoría ya puestos.
  final ValueChanged<MovementsPreset>? onOpenMovements;

  /// Reloj inyectable para las pruebas.
  final DateTime Function()? clock;

  /// Avisa de que los datos pudieron cambiar: se actualiza sin perder el periodo,
  /// la cuenta ni la moneda que se estaban viendo.
  final Listenable? refresh;
  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  StatsPeriod _period = StatsPeriod.days30;
  StatsRange? _custom;
  String? _account, _currency, _error;
  String _kind = 'expense';
  List<Account> _accounts = [];
  Statistics? _report;
  bool _loading = true, _table = false;
  int? _selected;
  int _generation = 0;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();
  StatsRange get _range => rangeFor(_period, _now, custom: _custom);

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_onRefresh);
    _load();
  }

  @override
  void didUpdateWidget(covariant StatisticsScreen old) {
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

  /// [silent]: actualización en segundo plano; si falla se conserva el informe.
  Future<void> _load({bool silent = false}) async {
    final generation = ++_generation;
    final range = _range;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        widget.repository.statistics(widget.workspace.id, {
          'from': apiDate(range.from),
          'to': apiDate(range.to),
          'granularity': range.granularity,
          'compare': 'previous',
          'accountId': ?_account,
        }),
        widget.finance.accounts(widget.workspace.id),
      ]);
      if (!mounted || generation != _generation) return;
      final report = results[0] as Statistics;
      setState(() {
        _report = report;
        _accounts = results[1] as List<Account>;
        _currency = _pickCurrency(report);
        _selected = null;
      });
    } catch (error) {
      if (mounted &&
          generation == _generation &&
          !(silent && _report != null)) {
        setState(() {
          _report = null;
          _error = error is ApiException
              ? error.message
              : 'No pudimos cargar las estadísticas.';
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  /// Mantiene la moneda elegida si aún tiene datos; si no, la del espacio y,
  /// en su defecto, la que más movimientos tenga.
  String? _pickCurrency(Statistics report) {
    final codes = report.totals.map((total) => total.currency).toList();
    if (codes.contains(_currency)) return _currency;
    if (codes.contains(widget.workspace.currency)) {
      return widget.workspace.currency;
    }
    if (codes.isEmpty) return null;
    final busiest = [...report.totals]
      ..sort((a, b) => b.count.compareTo(a.count));
    return busiest.first.currency;
  }

  void _setPeriod(StatsPeriod period) {
    if (period == _period && period != StatsPeriod.custom) return;
    setState(() => _period = period);
    _load();
  }

  Future<void> _pickRange() async {
    final range = _range;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: DateTimeRange(start: range.from, end: range.to),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _custom = StatsRange(picked.start, picked.end);
      _period = StatsPeriod.custom;
    });
    _load();
  }

  String _periodTitle() => _period == StatsPeriod.custom
      ? formatRange(_range.from, _range.to)
      : periodName(_period).toLowerCase();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = _report;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
        children: [
          Text('Estadísticas', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final period in StatsPeriod.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        period == StatsPeriod.custom &&
                                _period == StatsPeriod.custom
                            ? formatRange(_range.from, _range.to)
                            : periodName(period),
                      ),
                      selected: _period == period,
                      onSelected: (_) => period == StatsPeriod.custom
                          ? _pickRange()
                          : _setPeriod(period),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _Filters(
            accounts: _accounts,
            account: _account,
            currencies: report?.totals.map((t) => t.currency).toList() ?? [],
            currency: _currency,
            onAccount: (id) {
              setState(() => _account = id.isEmpty ? null : id);
              _load();
            },
            onCurrency: (code) => setState(() {
              _currency = code;
              _selected = null;
            }),
          ),
          if (_loading && report != null)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_error != null)
            ErrorPanel(message: _error!, retry: _load)
          else if (report == null)
            const _StatsSkeleton()
          else
            // Al recargar se conserva el dibujo anterior, atenuado, sin saltos.
            AnimatedOpacity(
              duration: motionDuration(
                context,
                const Duration(milliseconds: 150),
              ),
              opacity: _loading ? .5 : 1,
              child: IgnorePointer(
                ignoring: _loading,
                child: _content(context, report),
              ),
            ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Statistics report) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final hidden = privacy.hideTotals;
    final currency = _currency;
    final total = currency == null ? null : report.totalsFor(currency);
    if (currency == null || total == null) {
      return const EmptyState(
        title: 'No hay ingresos o gastos en este período.',
        message: 'Prueba con otro período o registra un movimiento con el botón «+»: aquí verás cómo evolucionan tus ingresos y gastos.',
      );
    }
    final previous = report.previous?.totalsFor(currency);
    final points = report.seriesFor(currency);
    final selected = _selected != null && _selected! < points.length
        ? _selected
        : null;
    final range = _range;
    final colors = PistoColors.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final previousCategories =
        report.previous?.categories
            .where((row) => row.currency == currency && row.kind == _kind)
            .toList() ??
        const <CategoryTotal>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text('Gastos · ${_periodTitle()}', style: muted),
        const SizedBox(height: 2),
        Semantics(
          header: true,
          child: Text(
            privacy.total(total.expense, currency),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
            ),
          ),
        ),
        const SizedBox(height: 4),
        _Delta(
          current: total.expense,
          previous: previous?.expense,
          hasComparison: report.previous != null,
          upIsGood: false,
          fallback: 'gastos',
        ),
        if (report.previous != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Período anterior: ${formatRange(parseApiDay(report.previous!.from), parseApiDay(report.previous!.to))}',
              style: muted,
            ),
          ),
        const SizedBox(height: 16),
        StatTrio(
          income: total.income,
          expense: total.expense,
          net: total.net,
          previous: previous,
          currency: currency,
          hidden: hidden,
        ),
        const SizedBox(height: 20),
        // Con fuente grande la leyenda baja a otra línea en vez de desbordar.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text('Ingresos y gastos', style: theme.textTheme.titleMedium),
            Wrap(
              spacing: 12,
              children: [
                _LegendDot(color: colors.income, label: 'Ingresos'),
                _LegendDot(color: theme.colorScheme.onSurface, label: 'Gastos'),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        FlowBars(
          points: points,
          granularity: report.granularity,
          selected: selected,
          onSelected: (index) => setState(() => _selected = index),
          hidden: hidden,
          semanticLabel:
              'Ingresos y gastos por ${_unit(report.granularity)}, ${points.length} tramos entre ${formatRange(range.from, range.to)}. Toca un tramo para ver su detalle.',
        ),
        const SizedBox(height: 8),
        if (points.isNotEmpty)
          _Readout(
            caption: selected == null
                ? null
                : periodCaption(points[selected].period, report.granularity),
            point: selected == null ? null : points[selected],
            currency: currency,
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _table = !_table),
            icon: Icon(
              _table ? Icons.expand_less : Icons.table_rows_outlined,
              size: 18,
            ),
            label: Text(_table ? 'Ocultar tabla' : 'Ver como tabla'),
          ),
        ),
        ContentResize(
          child: _table
              ? _FlowTable(
                  points: points,
                  granularity: report.granularity,
                  currency: currency,
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text('Por categoría', style: theme.textTheme.titleMedium),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'expense', label: Text('Gastos')),
                ButtonSegment(value: 'income', label: Text('Ingresos')),
              ],
              selected: {_kind},
              onSelectionChanged: (value) =>
                  setState(() => _kind = value.single),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (context) {
            final rows = report.categoriesFor(currency, _kind);
            if (rows.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  _kind == 'expense'
                      ? 'Sin gastos en este período.'
                      : 'Sin ingresos en este período.',
                  style: muted,
                ),
              );
            }
            return CategoryBreakdown(
              rows: rows,
              currency: currency,
              kind: _kind,
              hidden: hidden,
              previous: previousCategories,
              onSelect: widget.onOpenMovements == null
                  ? null
                  : (row) => widget.onOpenMovements!(
                      MovementsPreset(
                        kind: _kind,
                        categoryId: row.id,
                        accountId: _account,
                        from: range.from,
                        to: range.to,
                      ),
                    ),
            );
          },
        ),
      ],
    );
  }

  String _unit(String granularity) => switch (granularity) {
    'day' => 'día',
    'week' => 'semana',
    _ => 'mes',
  };
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.accounts,
    required this.account,
    required this.currencies,
    required this.currency,
    required this.onAccount,
    required this.onCurrency,
  });
  final List<Account> accounts;
  final String? account, currency;
  final List<String> currencies;
  final ValueChanged<String> onAccount;
  final ValueChanged<String> onCurrency;
  @override
  Widget build(BuildContext context) {
    final selected = accounts.where((a) => a.id == account).firstOrNull;
    final codes = [...currencies]..sort();
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (accounts.length > 1)
          PopupMenuButton<String>(
            tooltip: 'Filtrar por cuenta',
            onSelected: onAccount,
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('Todas las cuentas')),
              for (final item in accounts)
                PopupMenuItem(
                  value: item.id,
                  child: Text(
                    '${item.name} · ${item.currency}${item.archived ? ' (archivada)' : ''}',
                  ),
                ),
            ],
            child: Chip(
              avatar: const Icon(
                Icons.account_balance_wallet_outlined,
                size: 18,
              ),
              label: Text('Cuenta: ${selected?.name ?? 'Todas'}'),
              deleteIcon: const Icon(Icons.arrow_drop_down),
              onDeleted: null,
            ),
          ),
        if (codes.length > 1)
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              for (final code in codes)
                ButtonSegment(value: code, label: Text(code)),
            ],
            selected: {currency ?? codes.first},
            onSelectionChanged: (value) => onCurrency(value.single),
          ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

/// «↓ 8.3 % menos que el periodo anterior». El verde solo marca lo favorable;
/// el rojo se reserva a saldos negativos, así que lo desfavorable va en tinta.
class _Delta extends StatelessWidget {
  const _Delta({
    required this.current,
    required this.previous,
    required this.hasComparison,
    required this.upIsGood,
    required this.fallback,
  });
  final BigInt current;
  final BigInt? previous;
  final bool hasComparison, upIsGood;
  final String fallback;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (!hasComparison) return const SizedBox.shrink();
    final change = previous == null
        ? null
        : variationPercent(current, previous!);
    if (change == null) {
      return Text(
        'Sin $fallback en el período anterior para comparar.',
        style: muted,
      );
    }
    final good = upIsGood ? change > 0 : change < 0;
    final arrow = change > 0
        ? '↑'
        : change < 0
        ? '↓'
        : '=';
    final text = change == 0
        ? 'Igual que el período anterior'
        : '$arrow ${formatVariation(change)} ${change > 0 ? 'más' : 'menos'} que el período anterior';
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: good ? PistoColors.of(context).income : null,
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({
    required this.caption,
    required this.point,
    required this.currency,
  });

  /// Sin tramo elegido se muestra una pista en lugar del detalle.
  final String? caption;
  final String currency;
  final SeriesPoint? point;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final point = this.point;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: .6,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: point == null
            ? Text(
                'Toca una barra para ver el detalle de ese tramo.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            : Text.rich(
                TextSpan(
                  style: theme.textTheme.bodyMedium,
                  children: [
                    TextSpan(
                      text: caption,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text:
                          ' · Ingresos ${privacy.total(point.income, currency)} · Gastos ${privacy.total(point.expense, currency)} · Neto ${privacy.total(point.net, currency, signed: true)}',
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// La misma información de la gráfica en una tabla, para quien no la ve o
/// prefiere cifras exactas.
class _FlowTable extends StatelessWidget {
  const _FlowTable({
    required this.points,
    required this.granularity,
    required this.currency,
  });
  final List<SeriesPoint> points;
  final String granularity, currency;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final head = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(1.3),
        1: FlexColumnWidth(1.4),
        2: FlexColumnWidth(1.4),
        3: FlexColumnWidth(1.4),
      },
      children: [
        TableRow(
          children: [
            for (final label in ['Tramo', 'Ingresos', 'Gastos', 'Neto'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  label,
                  style: head,
                  textAlign: label == 'Tramo'
                      ? TextAlign.left
                      : TextAlign.right,
                ),
              ),
          ],
        ),
        for (final point in points)
          TableRow(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            children: [
              for (final (index, text) in [
                axisLabel(point.period, granularity),
                privacy.total(point.income, currency),
                privacy.total(point.expense, currency),
                privacy.total(point.net, currency, signed: true),
              ].indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    text,
                    textAlign: index == 0 ? TextAlign.left : TextAlign.right,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Forma del informe mientras llega: total, comparación, tres cifras y gráfica.
class _StatsSkeleton extends StatelessWidget {
  const _StatsSkeleton();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando estadísticas…',
    liveRegion: true,
    child: const Padding(
      padding: EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Skeleton(width: 160, height: 12),
          SizedBox(height: 10),
          Skeleton(width: 190, height: 30, radius: 10),
          SizedBox(height: 10),
          Skeleton(width: 130, height: 14),
          SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: Skeleton(height: 64, radius: 14)),
              SizedBox(width: 10),
              Expanded(child: Skeleton(height: 64, radius: 14)),
              SizedBox(width: 10),
              Expanded(child: Skeleton(height: 64, radius: 14)),
            ],
          ),
          SizedBox(height: 24),
          Skeleton(height: 150, radius: 14),
          SizedBox(height: 24),
          Skeleton(width: 110, height: 16),
          SizedBox(height: 12),
          Skeleton(height: 12),
          SizedBox(height: 12),
          Skeleton(height: 12),
        ],
      ),
    ),
  );
}
