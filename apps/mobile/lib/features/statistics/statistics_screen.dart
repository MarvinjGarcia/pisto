import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/api/api_client.dart';
import '../../core/charts/chart_format.dart';
import '../../core/format.dart';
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
import 'monthly_bars.dart';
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
    this.initialAccount,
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

  /// La cuenta que se mira al abrir (desde el detalle de una cuenta).
  final String? initialAccount;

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

/// Las tres pestañas de arriba: «Semana | Mes | Año».
enum _Segment {
  week('Semana', StatsPeriod.days7),
  month('Mes', StatsPeriod.thisMonth),
  year('Año', StatsPeriod.thisYear);

  const _Segment(this.label, this.period);
  final String label;
  final StatsPeriod period;

  /// La pestaña que corresponde a un periodo; los del menú (30 o 90 días, otro
  /// rango) no encienden ninguna. El mes anterior sigue siendo «Mes».
  static _Segment? of(StatsPeriod period) => switch (period) {
    StatsPeriod.days7 => week,
    StatsPeriod.thisMonth || StatsPeriod.lastMonth => month,
    StatsPeriod.thisYear => year,
    _ => null,
  };
}

/// Cuántas categorías se ven antes de «Ver todo».
const _categoryLimit = 5;

/// Cuántos meses lleva «Gastos por mes».
const _monthCount = 6;

class _StatisticsScreenState extends State<StatisticsScreen> {
  StatsPeriod _period = StatsPeriod.thisMonth;
  StatsRange? _custom;
  late String? _account = widget.initialAccount;
  String? _currency, _error;

  /// Lo que cuentan las tarjetas de debajo del resumen (lo eligen «Entró» y
  /// «Salió»).
  StatMetric _metric = StatMetric.expense;
  List<Account> _accounts = [];
  List<Category> _categories = const [];
  Statistics? _report;
  bool _loading = true, _allCategories = false;
  int _generation = 0;

  /// Los últimos meses para «Gastos por mes»: un informe mensual aparte, que no
  /// cambia al pasar de Semana a Mes o Año (sí con la cuenta o el mes final).
  Statistics? _months;
  String? _monthsKey;
  bool _monthsFailed = false;
  int _monthsGeneration = 0;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();
  StatsRange get _range => rangeFor(_period, _now, custom: _custom);

  String get _kind => _metric == StatMetric.income ? 'income' : 'expense';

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
    _monthsGeneration++;
    super.dispose();
  }

  void _onRefresh() {
    if (mounted) _load(silent: true);
  }

  /// [silent]: actualización en segundo plano; si falla se conserva el informe.
  /// [keepMonths]: solo cambió el periodo; los meses se reutilizan si son los
  /// mismos.
  Future<void> _load({bool silent = false, bool keepMonths = false}) async {
    final generation = ++_generation;
    final range = _range;
    var loaded = false;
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
      });
      loaded = true;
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
    // Los meses se piden después del informe, que es lo que se ve primero.
    if (loaded && mounted && generation == _generation) {
      await _loadMonths(reuse: keepMonths);
    }
  }

  /// Los [_monthCount] meses que terminan en el del final del periodo, con la
  /// misma cuenta. Con [reuse] no se vuelven a pedir si ya están.
  Future<void> _loadMonths({bool reuse = false}) async {
    final end = _range.to;
    final from = DateTime(end.year, end.month - (_monthCount - 1));
    final key = '${_account ?? ''}|${apiDate(from)}|${apiDate(end)}';
    if (reuse && key == _monthsKey && _months != null) return;
    final generation = ++_monthsGeneration;
    setState(() {
      // Con otros meses no se deja ver lo anterior; al actualizar los mismos,
      // sí, mientras llegan.
      if (key != _monthsKey) _months = null;
      _monthsKey = key;
      _monthsFailed = false;
    });
    try {
      final report = await widget.repository.statistics(widget.workspace.id, {
        'from': apiDate(from),
        'to': apiDate(end),
        'granularity': 'month',
        'accountId': ?_account,
      });
      if (!mounted || generation != _monthsGeneration) return;
      setState(() => _months = report);
    } catch (_) {
      if (!mounted || generation != _monthsGeneration) return;
      if (_months == null) setState(() => _monthsFailed = true);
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
    _load(keepMonths: true);
  }

  void _setAccount(String? id) {
    if (id == _account) return;
    setState(() => _account = id);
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
    _load(keepMonths: true);
  }

  /// El nombre del periodo a la derecha de las pestañas: «Diciembre», «2026»,
  /// «6 dic – 12 dic»…
  String _periodLabel() {
    final range = _range;
    final now = _now;
    return switch (_period) {
      StatsPeriod.thisMonth || StatsPeriod.lastMonth => _capitalized(
        formatMonthYear(range.from, now: now),
      ),
      StatsPeriod.thisYear => '${range.from.year}',
      StatsPeriod.days30 || StatsPeriod.days90 => periodName(_period),
      StatsPeriod.days7 ||
      StatsPeriod.custom => formatRange(range.from, range.to),
    };
  }

  /// Lo que se elige en el menú del nombre del periodo.
  void _onMenu(String value) {
    final (kind, rest) = switch (value.indexOf(':')) {
      -1 => (value, ''),
      final i => (value.substring(0, i), value.substring(i + 1)),
    };
    switch (kind) {
      case 'period':
        _setPeriod(StatsPeriod.values.byName(rest));
      case 'custom':
        _pickRange();
      case 'account':
        _setAccount(rest.isEmpty ? null : rest);
      case 'currency':
        setState(() => _currency = rest);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final accountName = _account == null
        ? null
        : _accounts.where((a) => a.id == _account).firstOrNull?.name;
    final codes = report == null
        ? const <String>[]
        : (report.totals.map((t) => t.currency).toList()..sort());
    return PistoRefresh(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 8, 20, navBarClearance(context)),
        children: [
          const ScreenTitle('Estadísticas'),
          const SizedBox(height: 8),
          // Con letra grande el nombre del periodo baja a otra línea.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                _PeriodSwitch(
                  selected: _Segment.of(_period),
                  onSelected: (segment) => _setPeriod(segment.period),
                ),
                _PeriodMenu(
                  label: codes.length > 1 && _currency != null
                      ? '${_periodLabel()} · $_currency'
                      : _periodLabel(),
                  items: (context) => _menuItems(context, codes),
                  onSelected: _onMenu,
                ),
              ],
            ),
          ),
          // La cuenta elegida (desde su detalle o desde el menú) se ve y se
          // quita aquí.
          if (accountName != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text('Solo $accountName'),
                  onDeleted: () => _setAccount(null),
                  deleteButtonTooltipMessage: 'Ver todas las cuentas',
                ),
              ),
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

  /// El menú del nombre del periodo: los periodos que no tienen pestaña y, si
  /// hace falta, la cuenta y la moneda.
  List<PopupMenuEntry<String>> _menuItems(
    BuildContext context,
    List<String> codes,
  ) {
    final theme = Theme.of(context);
    PopupMenuItem<String> title(String text) => PopupMenuItem<String>(
      enabled: false,
      height: 32,
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    final range = _range;
    return [
      title('Período'),
      for (final period in [
        StatsPeriod.lastMonth,
        StatsPeriod.days30,
        StatsPeriod.days90,
      ])
        CheckedPopupMenuItem(
          value: 'period:${period.name}',
          checked: _period == period,
          child: Text(periodName(period)),
        ),
      CheckedPopupMenuItem(
        value: 'custom',
        checked: _period == StatsPeriod.custom,
        child: Text(
          _period == StatsPeriod.custom
              ? formatRange(range.from, range.to)
              : 'Otro rango…',
        ),
      ),
      if (_accounts.length > 1) ...[
        const PopupMenuDivider(),
        title('Cuenta'),
        CheckedPopupMenuItem(
          value: 'account:',
          checked: _account == null,
          child: const Text('Todas las cuentas'),
        ),
        for (final item in _accounts)
          CheckedPopupMenuItem(
            value: 'account:${item.id}',
            checked: _account == item.id,
            child: Text(
              '${item.name} · ${item.currency}${item.archived ? ' (archivada)' : ''}',
            ),
          ),
      ],
      if (codes.length > 1) ...[
        const PopupMenuDivider(),
        title('Moneda'),
        for (final code in codes)
          CheckedPopupMenuItem(
            value: 'currency:$code',
            checked: _currency == code,
            child: Text(code),
          ),
      ],
    ];
  }

  Widget _content(BuildContext context, Statistics report) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final hidden = privacy.hideTotals;
    final currency = _currency;
    final total = currency == null ? null : report.totalsFor(currency);
    if (currency == null || total == null) {
      return const EmptyState(
        mascot: MascotPose.think,
        title: 'No hay ingresos o gastos en este período.',
        message: 'Prueba con otro período o registra un movimiento con el botón «+»: aquí verás cómo evolucionan tus ingresos y gastos.',
      );
    }
    final previous = report.previous?.totalsFor(currency);
    final range = _range;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final title = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w800,
    );
    final metric = _metric;
    final income = metric == StatMetric.income;
    final kind = _kind;
    String money(BigInt value, {bool signed = false}) =>
        privacy.total(value, currency, signed: signed);
    final previousCategories =
        report.previous?.categories
            .where((row) => row.currency == currency && row.kind == kind)
            .toList() ??
        const <CategoryTotal>[];
    final previousPeriod = report.previous;
    final previousRange = previousPeriod == null
        ? null
        : formatRange(
            parseApiDay(previousPeriod.from),
            parseApiDay(previousPeriod.to),
          );
    // «↑ 25.0 % más · vs. 12 ago – 10 sept» de cada cifra: vive en la ayuda de su
    // columna (pulsación prolongada y lector de pantalla).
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
    final rows = report.categoriesFor(currency, kind);
    final months = _months;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        // El resumen: lo que entró, salió y quedó, y de qué tarjeta salió.
        _Panel(
          children: [
            StatTrio(
              income: total.income,
              expense: total.expense,
              net: total.net,
              comparisons: comparisons,
              currency: currency,
              hidden: hidden,
              selected: metric,
              onSelected: (value) => setState(() => _metric = value),
            ),
            // Con una cuenta elegida el reparto no diría nada.
            if (widget.movements != null && _account == null)
              AccountSplit(
                repository: widget.movements!,
                workspace: widget.workspace.id,
                accounts: _accounts,
                currency: currency,
                kind: kind,
                from: range.from,
                to: range.to,
                refresh: report,
                onOpen: widget.onOpenMovements == null
                    ? null
                    : (account) => widget.onOpenMovements!(
                        MovementsPreset(
                          kind: kind,
                          accountId: account.id,
                          from: range.from,
                          to: range.to,
                        ),
                      ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _Panel(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      income ? 'Ingresos por mes' : 'Gastos por mes',
                      style: title,
                    ),
                  ),
                ),
                Text(
                  'últimos $_monthCount',
                  style: muted?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (months != null)
              MonthlyBars(
                months: monthsEndingAt(
                  range.to,
                  months.seriesFor(currency),
                  value: (p) => income ? p.income : p.expense,
                  count: _monthCount,
                ),
                currency: currency,
                hidden: hidden,
              )
            else if (_monthsFailed)
              Row(
                children: [
                  Expanded(
                    child: Text('No pudimos cargar los meses.', style: muted),
                  ),
                  TextButton(
                    onPressed: _loadMonths,
                    child: const Text('Reintentar'),
                  ),
                ],
              )
            else
              const Skeleton(height: 140, radius: PistoTokens.radiusMd),
          ],
        ),
        const SizedBox(height: 12),
        _Panel(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      income ? 'De dónde vino' : 'En qué se fue',
                      style: title,
                    ),
                  ),
                ),
                if (rows.length > _categoryLimit)
                  TextButton(
                    onPressed: () =>
                        setState(() => _allCategories = !_allCategories),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      visualDensity: VisualDensity.compact,
                      textStyle: theme.textTheme.labelLarge?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                    child: Text(_allCategories ? 'Ver menos' : 'Ver todo'),
                  )
                else
                  // Mismo alto con o sin el enlace.
                  const SizedBox(height: 40),
              ],
            ),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 14),
                child: Text(
                  income
                      ? 'Sin ingresos en este período.'
                      : 'Sin gastos en este período.',
                  style: muted,
                ),
              )
            else
              CategoryBreakdown(
                rows: rows,
                currency: currency,
                kind: kind,
                hidden: hidden,
                previous: previousCategories,
                categories: _categories,
                limit: _allCategories ? null : _categoryLimit,
                // Tocar una categoría abre su detalle por nota; desde ahí se va a
                // sus movimientos.
                onDetail: (row, color) => _openCategoryNotes(
                  row: row,
                  color: color,
                  kind: kind,
                  currency: currency,
                  range: range,
                ),
              ),
          ],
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
}

/// «diciembre» → «Diciembre».
String _capitalized(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

/// «Semana | Mes | Año» en una píldora blanca; la elegida, en tinta.
class _PeriodSwitch extends StatelessWidget {
  const _PeriodSwitch({required this.selected, required this.onSelected});
  final _Segment? selected;
  final ValueChanged<_Segment> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: PistoColors.of(context).line,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, segment) in _Segment.values.indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            // Con letra muy grande cada pestaña se encoge en lugar de desbordar.
            Flexible(
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  selected: segment == selected,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: () => onSelected(segment),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: motionDuration(context, PistoMotion.fast),
                        curve: PistoMotion.curve,
                        constraints: const BoxConstraints(minHeight: 34),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: segment == selected
                              ? scheme.onSurface
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            segment.label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontSize: 13,
                              fontWeight: segment == selected
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              color: segment == selected
                                  ? scheme.surface
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// El nombre del periodo («Diciembre»). Al tocarlo ofrece los periodos sin
/// pestaña (mes anterior, 30 o 90 días, otro rango), la cuenta y la moneda.
class _PeriodMenu extends StatelessWidget {
  const _PeriodMenu({
    required this.label,
    required this.items,
    required this.onSelected,
  });
  final String label;
  final PopupMenuItemBuilder<String> items;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<String>(
      tooltip: 'Período y filtros',
      onSelected: onSelected,
      itemBuilder: items,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              LucideIcons.chevronDown,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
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

/// Forma del informe mientras llega: Entró / Salió / Quedó, las barras de los
/// meses y la lista de categorías, cada una en su tarjeta blanca.
class _StatsSkeleton extends StatelessWidget {
  const _StatsSkeleton();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando estadísticas…',
    liveRegion: true,
    child: ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SkeletonPanel(
              child: Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Skeleton(width: 46, height: 11),
                          SizedBox(height: 10),
                          Skeleton(height: 22),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SkeletonPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Skeleton(width: 150, height: 15),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 120,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (i, h) in const [
                          .45,
                          .7,
                          .55,
                          .9,
                          .6,
                          .8,
                        ].indexed) ...[
                          if (i > 0) const SizedBox(width: 14),
                          Expanded(child: Skeleton(height: 120 * h, radius: 8)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SkeletonPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Skeleton(width: 120, height: 15),
                  for (var i = 0; i < 4; i++) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Skeleton(height: 32, circle: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Skeleton(width: 90.0 + i * 18, height: 12),
                              const SizedBox(height: 8),
                              Skeleton(height: 6, radius: 3),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Skeleton(width: 56, height: 13),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Una tarjeta blanca con su contenido en columna.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14),
  });
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );
}
