import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/pisto_refresh.dart';
import '../../core/api/api_client.dart';
import '../../core/charts/chart_format.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/screen_title.dart';
import '../categories/category.dart';
import '../categories/category_presentation.dart';
import '../movements/movement_repository.dart';
import '../movements/movements_preset.dart';
import '../workspaces/finance_repository.dart';
import 'account_split.dart';
import 'category_breakdown.dart';
import 'category_notes_sheet.dart';
import 'flow_bars.dart';
import 'stat_trio.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';
import '../../core/theme/tokens.g.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
    this.movements,
    this.onOpenMovements,
    this.clock,
    this.refresh,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final StatisticsRepository repository;

  /// Para repartir el gasto (o el ingreso) entre las cuentas; sin él, no se
  /// muestra ese reparto.
  final MovementRepository? movements;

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

  /// Lo que se mira (lo elige el trío de cifras) y, solo con el neto, de qué tipo
  /// es el reparto por categoría.
  StatMetric _metric = StatMetric.expense;
  String _netKind = 'expense';
  List<Account> _accounts = [];
  List<Category> _categories = const [];
  Statistics? _report;
  bool _loading = true, _table = false;
  int? _selected;
  int _generation = 0;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();
  StatsRange get _range => rangeFor(_period, _now, custom: _custom);

  String get _kind => switch (_metric) {
    StatMetric.expense => 'expense',
    StatMetric.income => 'income',
    StatMetric.net => _netKind,
  };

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
        // Solo da color a las porciones: si falla, se usa la paleta de la gráfica.
        widget.finance
            .categories(widget.workspace.id)
            .catchError((Object _) => <Category>[]),
      ]);
      if (!mounted || generation != _generation) return;
      final report = results[0] as Statistics;
      setState(() {
        _report = report;
        _accounts = results[1] as List<Account>;
        _categories = results[2] as List<Category>;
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
    final report = _report;
    return PistoRefresh(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
        children: [
          const ScreenTitle('Estadísticas'),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                // Los chips que siguen se desvanecen antes del botón de cuenta
                // en lugar de cortarse en seco contra él.
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => LinearGradient(
                    colors: const [
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: [0, _accounts.length > 1 ? .86 : .94, 1],
                  ).createShader(rect),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(right: 24),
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
                              showCheckmark: false,
                              selected: _period == period,
                              onSelected: (_) => period == StatsPeriod.custom
                                  ? _pickRange()
                                  : _setPeriod(period),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_accounts.length > 1)
                _AccountMenu(
                  accounts: _accounts,
                  account: _account,
                  onSelected: (id) {
                    setState(() => _account = id.isEmpty ? null : id);
                    _load();
                  },
                ),
            ],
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

  /// Los meses anteriores al primer movimiento no aportan nada a la gráfica
  /// anual: se empieza donde hay datos.
  List<SeriesPoint> _withoutLeadingEmpty(List<SeriesPoint> points) {
    final first = points.indexWhere(
      (p) => p.income != BigInt.zero || p.expense != BigInt.zero,
    );
    return first <= 0 ? points : points.sublist(first);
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
    final all = report.seriesFor(currency);
    final points = report.granularity == 'month'
        ? _withoutLeadingEmpty(all)
        : all;
    final selected = _selected != null && _selected! < points.length
        ? _selected
        : null;
    final range = _range;
    final colors = PistoColors.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final metric = _metric;
    final series = switch (metric) {
      StatMetric.expense => FlowSeries.expense,
      StatMetric.income => FlowSeries.income,
      StatMetric.net => FlowSeries.both,
    };
    final unit = _unit(report.granularity);
    final chartTitle = switch (metric) {
      StatMetric.expense => 'Gasto por $unit',
      StatMetric.income => 'Ingreso por $unit',
      StatMetric.net => 'Ingresos y gastos',
    };
    BigInt valueOf(SeriesPoint point) =>
        metric == StatMetric.income ? point.income : point.expense;
    BigInt average(BigInt Function(SeriesPoint) pick) => points.isEmpty
        ? BigInt.zero
        : points.fold(BigInt.zero, (sum, p) => sum + pick(p)) ~/
              BigInt.from(points.length);
    final metricAverage = average(valueOf);
    var peak = -1;
    if (metric != StatMetric.net) {
      var best = BigInt.zero;
      for (var i = 0; i < points.length; i++) {
        if (valueOf(points[i]) > best) {
          best = valueOf(points[i]);
          peak = i;
        }
      }
    }
    String money(BigInt value, {bool signed = false}) =>
        privacy.total(value, currency, signed: signed);
    final kind = _kind;
    final previousCategories =
        report.previous?.categories
            .where((row) => row.currency == currency && row.kind == kind)
            .toList() ??
        const <CategoryTotal>[];
    final accountName = _accounts
        .where((account) => account.id == _account)
        .firstOrNull
        ?.name;
    final codes = report.totals.map((t) => t.currency).toList()..sort();
    final previousPeriod = report.previous;
    final metricName = switch (metric) {
      StatMetric.expense => 'Gastos',
      StatMetric.income => 'Ingresos',
      StatMetric.net => 'Neto',
    };
    final caption =
        '$metricName · ${_periodTitle()}${accountName == null ? '' : ' · $accountName'}';
    final previousRange = previousPeriod == null
        ? null
        : formatRange(
            parseApiDay(previousPeriod.from),
            parseApiDay(previousPeriod.to),
          );
    // «↑ 25.0 % más · vs. 12 ago – 10 sept» de cada cifra: vive en la ayuda de su
    // pestaña (pulsación prolongada y lector de pantalla) en lugar de repetir
    // en una línea el porcentaje que ya se ve bajo la cifra.
    final comparisons = {
      for (final m in StatMetric.values)
        m: _periodComparison(
          metric: m,
          current: total,
          previous: previous,
          hasComparison: previousPeriod != null,
          previousRange: previousRange,
          money: money,
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        StatTrio(
          income: total.income,
          expense: total.expense,
          net: total.net,
          previous: previous,
          comparisons: comparisons,
          currency: currency,
          hidden: hidden,
          selected: metric,
          onSelected: (value) => setState(() {
            _metric = value;
            _selected = null;
          }),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text(caption, style: muted)),
                ],
              ),
            ),
            if (codes.length > 1)
              _CurrencyMenu(
                currency: currency,
                currencies: codes,
                onSelected: (code) => setState(() {
                  _currency = code;
                  _selected = null;
                }),
              ),
          ],
        ),
        // Con una cuenta elegida el reparto no diría nada.
        if (widget.movements != null && _account == null)
          AccountSplit(
            repository: widget.movements!,
            workspace: widget.workspace.id,
            accounts: _accounts,
            currency: currency,
            kind: metric == StatMetric.income ? 'income' : 'expense',
            from: range.from,
            to: range.to,
            refresh: report,
            onOpen: widget.onOpenMovements == null
                ? null
                : (account) => widget.onOpenMovements!(
                    MovementsPreset(
                      kind: metric == StatMetric.income ? 'income' : 'expense',
                      accountId: account.id,
                      from: range.from,
                      to: range.to,
                    ),
                  ),
          ),
        const SizedBox(height: 20),
        // Con fuente grande la leyenda baja a otra línea en vez de desbordar.
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(chartTitle, style: theme.textTheme.titleMedium),
                  if (metric == StatMetric.net)
                    Wrap(
                      spacing: 12,
                      children: [
                        _LegendDot(color: colors.income, label: 'Ingresos'),
                        _LegendDot(
                          color: theme.colorScheme.onSurface,
                          label: 'Gastos',
                        ),
                      ],
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: _table ? 'Ocultar tabla' : 'Ver como tabla',
              onPressed: () => setState(() => _table = !_table),
              icon: Icon(
                _table ? LucideIcons.chevronUp : LucideIcons.rows3,
                size: 22,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FlowBars(
          points: points,
          granularity: report.granularity,
          selected: selected,
          series: series,
          average: metric == StatMetric.net ? null : drawValue(metricAverage),
          onSelected: (index) => setState(() => _selected = index),
          hidden: hidden,
          semanticLabel:
              '${switch (metric) {
                StatMetric.expense => 'Gastos por $unit',
                StatMetric.income => 'Ingresos por $unit',
                StatMetric.net => 'Ingresos y gastos por $unit',
              }}, ${points.length} tramos entre ${formatRange(range.from, range.to)}. Toca un tramo para ver su detalle.',
        ),
        const SizedBox(height: 8),
        if (points.isNotEmpty)
          _Readout(
            parts: _readout(
              metric: metric,
              points: points,
              selected: selected,
              granularity: report.granularity,
              unit: unit,
              average: metricAverage,
              incomeAverage: average((p) => p.income),
              expenseAverage: average((p) => p.expense),
              peak: peak,
              valueOf: valueOf,
              money: money,
            ),
          ),
        ContentResize(
          child: _table
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _FlowTable(
                    points: points,
                    granularity: report.granularity,
                    currency: currency,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(switch (metric) {
              StatMetric.expense => 'Gastos por categoría',
              StatMetric.income => 'Ingresos por categoría',
              StatMetric.net => 'Por categoría',
            }, style: theme.textTheme.titleMedium),
            // Con gastos o ingresos el reparto sigue a la selección; con el neto
            // hay que decir de cuál de los dos se quiere.
            if (metric == StatMetric.net)
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'expense', label: Text('Gastos')),
                  ButtonSegment(value: 'income', label: Text('Ingresos')),
                ],
                selected: {_netKind},
                onSelectionChanged: (value) =>
                    setState(() => _netKind = value.single),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (context) {
            final rows = report.categoriesFor(currency, kind);
            if (rows.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  kind == 'expense'
                      ? 'Sin gastos en este período.'
                      : 'Sin ingresos en este período.',
                  style: muted,
                ),
              );
            }
            return CategoryBreakdown(
              rows: rows,
              currency: currency,
              kind: kind,
              hidden: hidden,
              previous: previousCategories,
              categories: _categories,
              // Tocar una categoría abre su detalle por nota; desde ahí se va a
              // sus movimientos.
              onDetail: (row, color) => _openCategoryNotes(
                row: row,
                color: color,
                kind: kind,
                currency: currency,
                range: range,
              ),
            );
          },
        ),
      ],
    );
  }

  /// La hoja con el reparto de una categoría por nota, con el mismo periodo,
  /// cuenta y moneda que se están viendo.
  void _openCategoryNotes({
    required CategoryTotal row,
    required Color color,
    required String kind,
    required String currency,
    required StatsRange range,
  }) {
    final id = row.id;
    if (id == null) return;
    final category = _categories.where((c) => c.id == id).firstOrNull;
    showCategoryNotes(
      context,
      repository: widget.repository,
      workspace: widget.workspace.id,
      row: row,
      category: presentedCategory(
        category: category,
        name: row.name,
        kind: kind,
        id: id,
      ),
      color: color,
      filters: {
        'from': apiDate(range.from),
        'to': apiDate(range.to),
        'kind': kind,
        'categoryId': id,
        'currency': currency,
        'accountId': ?_account,
      },
      period: formatRange(range.from, range.to),
      hidden: PrivacyScope.of(context).hideTotals,
      onOpenMovements: widget.onOpenMovements == null
          ? null
          : () => widget.onOpenMovements!(
              MovementsPreset(
                kind: kind,
                categoryId: id,
                accountId: _account,
                from: range.from,
                to: range.to,
              ),
            ),
    );
  }

  /// El texto de debajo de la gráfica: el detalle del tramo elegido o, sin
  /// elección, el promedio y el tramo más alto.
  ({String? bold, String rest}) _readout({
    required StatMetric metric,
    required List<SeriesPoint> points,
    required int? selected,
    required String granularity,
    required String unit,
    required BigInt average,
    required BigInt incomeAverage,
    required BigInt expenseAverage,
    required int peak,
    required BigInt Function(SeriesPoint) valueOf,
    required String Function(BigInt value, {bool signed}) money,
  }) {
    if (selected != null) {
      final point = points[selected];
      final caption = periodCaption(point.period, granularity);
      return metric == StatMetric.net
          ? (
              bold: caption,
              rest:
                  'Ingresos ${money(point.income)} · Gastos ${money(point.expense)} · Neto ${money(point.net, signed: true)}',
            )
          : (
              bold: caption,
              rest:
                  '${metric == StatMetric.income ? 'Ingresos' : 'Gastos'} ${money(valueOf(point))}',
            );
    }
    if (metric == StatMetric.net) {
      return (
        bold: 'Promedio por $unit',
        rest:
            'Ingresos ${money(incomeAverage)} · Gastos ${money(expenseAverage)}',
      );
    }
    if (peak < 0) {
      return (
        bold: null,
        rest: metric == StatMetric.expense
            ? 'Sin gastos en este período.'
            : 'Sin ingresos en este período.',
      );
    }
    return (
      bold: 'Promedio ${money(average)} por $unit',
      rest:
          'Más alto: ${periodCaption(points[peak].period, granularity)} · ${money(valueOf(points[peak]))}',
    );
  }

  String _unit(String granularity) => switch (granularity) {
    'day' => 'día',
    'week' => 'semana',
    _ => 'mes',
  };
}

/// Filtro por cuenta: un botón redondo junto a los periodos, que se tiñe
/// mientras hay una cuenta elegida (la cuenta se nombra bajo las cifras).
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({
    required this.accounts,
    required this.account,
    required this.onSelected,
  });
  final List<Account> accounts;
  final String? account;
  final ValueChanged<String> onSelected;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = account != null;
    return PopupMenuButton<String>(
      tooltip: 'Filtrar por cuenta',
      onSelected: onSelected,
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
      child: Container(
        width: 40,
        height: 40,
        margin: const EdgeInsets.only(left: 4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filtered ? scheme.primaryContainer : scheme.surface,
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: const Icon(LucideIcons.wallet, size: 20),
      ),
    );
  }
}

/// «HNL ⌄», como en Inicio: solo aparece si hay más de una moneda.
class _CurrencyMenu extends StatelessWidget {
  const _CurrencyMenu({
    required this.currency,
    required this.currencies,
    required this.onSelected,
  });
  final String currency;
  final List<String> currencies;
  final ValueChanged<String> onSelected;
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Cambiar moneda',
    initialValue: currency,
    onSelected: onSelected,
    itemBuilder: (_) => [
      for (final code in currencies)
        PopupMenuItem(value: code, child: Text(code)),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(currency, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(width: 4),
          const Icon(LucideIcons.chevronDown, size: 18),
        ],
      ),
    ),
  );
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

/// «↓ 8.3 % menos · vs. 19 ago – 17 sept»: la comparación con el periodo
/// anterior en una frase, o por qué no hay (null si no se pidió comparar). Con
/// el neto se compara la diferencia en dinero, porque un porcentaje sobre un
/// neto negativo no significa nada.
String? _periodComparison({
  required StatMetric metric,
  required CurrencyTotals current,
  required CurrencyTotals? previous,
  required bool hasComparison,
  required String? previousRange,
  required String Function(BigInt value, {bool signed}) money,
}) {
  if (!hasComparison) return null;
  final noun = switch (metric) {
    StatMetric.expense => 'gastos',
    StatMetric.income => 'ingresos',
    StatMetric.net => 'movimientos',
  };
  final String arrow, amount;
  final bool more, same;
  if (metric == StatMetric.net) {
    if (previous == null) {
      return 'Sin $noun en el período anterior para comparar.';
    }
    final diff = current.net - previous.net;
    same = diff == BigInt.zero;
    more = diff > BigInt.zero;
    amount = money(diff.abs());
    arrow = more ? '↑' : '↓';
  } else {
    final now = metric == StatMetric.income ? current.income : current.expense;
    final before = previous == null
        ? null
        : (metric == StatMetric.income ? previous.income : previous.expense);
    final change = before == null ? null : variationPercent(now, before);
    if (change == null) {
      return 'Sin $noun en el período anterior para comparar.';
    }
    same = change == 0;
    more = change > 0;
    amount = formatVariation(change);
    arrow = more ? '↑' : '↓';
  }
  if (same) return 'Igual que el período anterior';
  return '$arrow $amount ${more ? 'más' : 'menos'} · vs. $previousRange';
}

class _Readout extends StatelessWidget {
  const _Readout({required this.parts});

  /// Lo destacado y el resto del texto de lectura.
  final ({String? bold, String rest}) parts;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: SizedBox(
        width: double.infinity,
        // Sin caja: el promedio es una línea de lectura bajo la gráfica, no una
        // tarjeta. El dato principal en una línea y el resto debajo, para que ningún
        // importe se parta entre «L» y la cifra.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (parts.bold != null)
              Text(
                parts.bold!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            Text(
              parts.rest,
              style: parts.bold == null
                  ? theme.textTheme.bodyMedium
                  : theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
            ),
          ],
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
              for (final (index, (text, value)) in [
                (axisLabel(point.period, granularity), null),
                (privacy.total(point.income, currency), point.income),
                (privacy.total(point.expense, currency), point.expense),
                (privacy.total(point.net, currency, signed: true), point.net),
              ].indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    text,
                    textAlign: index == 0 ? TextAlign.left : TextAlign.right,
                    // Los ceros, apagados: lo que importa salta a la vista.
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: value == BigInt.zero
                          ? theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: .55,
                            )
                          : null,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Forma del informe mientras llega: tres cifras, comparación y gráfica.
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
          Row(
            children: [
              Expanded(
                child: Skeleton(height: 64, radius: PistoTokens.radiusMd),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Skeleton(height: 64, radius: PistoTokens.radiusMd),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Skeleton(height: 64, radius: PistoTokens.radiusMd),
              ),
            ],
          ),
          SizedBox(height: 16),
          Skeleton(width: 160, height: 12),
          SizedBox(height: 10),
          Skeleton(width: 190, height: 14),
          SizedBox(height: 24),
          Skeleton(height: 150, radius: PistoTokens.radiusMd),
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
