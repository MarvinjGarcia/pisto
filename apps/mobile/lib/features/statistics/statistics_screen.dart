import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/charts/pace_chart.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/widgets/screen_title.dart';
import '../categories/category.dart';
import '../categories/category_presentation.dart';
import '../movements/movements_preset.dart';
import '../workspaces/finance_repository.dart';
import 'account_breakdown.dart';
import 'category_breakdown.dart';
import 'category_notes_sheet.dart';
import 'pace.dart';
import 'period_bars.dart';
import 'stat_trio.dart';
import 'statistics_filters.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';
import '../../core/widgets/pressable.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
    this.initialAccount,
    this.onOpenMovements,
    this.clock,
    this.refresh,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final StatisticsRepository repository;

  /// La cuenta que se mira al abrir (desde el detalle de una cuenta).
  final String? initialAccount;

  /// Lleva a Movimientos con los filtros de una categoría o cuenta ya puestos.
  final ValueChanged<MovementsPreset>? onOpenMovements;

  /// Reloj inyectable para las pruebas.
  final DateTime Function()? clock;

  /// Avisa de que los datos pudieron cambiar: se actualiza sin perder el periodo,
  /// la cuenta ni la moneda que se estaban viendo.
  final Listenable? refresh;
  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

/// Cuántas categorías se ven antes de «Ver todo».
const _categoryLimit = 5;

/// Lo que está en pantalla: un informe con el periodo y la cuenta de los que es.
/// Las cifras y sus nombres salen siempre de aquí, así que no pueden ser de
/// periodos distintos aunque otra carga esté en marcha o falle.
class _View {
  _View({
    required this.period,
    required this.account,
    required this.barsEnd,
    required this.now,
    required this.report,
  }) : range = rangeOf(period, now),
       comparison = comparisonFor(period, now);
  final StatsPeriod period;
  final String? account;
  final DateTime? barsEnd;
  final DateTime now;
  final StatsRange range;
  final StatsComparison comparison;
  final Statistics report;

  /// El periodo anterior hasta la misma altura y entero. Llegan después que el
  /// informe; si fallan, simplemente no se compara.
  Statistics? before, beforeWhole;
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  /// Lo que se pidió ver. Mientras carga puede no ser lo que hay en [_view]; si
  /// falla, vuelve a serlo.
  StatsPeriod _period = const StatsPeriod.current(StatsSpan.month);
  late String? _account = widget.initialAccount;
  _View? _view;

  /// El momento de la última carga. Los nombres y las barras salen de aquí y no
  /// del reloj: pasada la medianoche siguen siendo los de las cifras que se ven.
  late DateTime _asOf = _now;

  /// La moneda elegida a mano. Sin elegir, sale sola en cada periodo.
  String? _currency;

  /// La que había antes de cambiar de cuenta, por si no se puede cargar.
  String? _currencyBefore;
  String? _error;

  /// Un cambio de periodo o de cuenta que no se pudo cargar, y cómo repetirlo.
  ({String message, VoidCallback retry})? _notice;

  /// Lo que se está contando (lo eligen «Entró» y «Salió»).
  StatMetric _metric = StatMetric.expense;
  bool _byAccount = false;
  List<Account> _accounts = [];
  List<Category> _categories = const [];
  bool _loading = true, _allCategories = false;
  int _generation = 0;

  /// Las barras: un informe por cada tanda que se ha visto, con la cuenta.
  final _barReports = <String, Statistics>{};
  String? _barsKey;
  DateTime? _barsEnd;
  bool _barsFailed = false;
  int _barsGeneration = 0;

  final _accountTotals = AccountTotals();

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  String get _kind => _metric == StatMetric.income ? 'income' : 'expense';

  BigInt _valueOf(SeriesPoint point) =>
      _metric == StatMetric.income ? point.income : point.expense;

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
    _barsGeneration++;
    _accountTotals.dispose();
    super.dispose();
  }

  void _onRefresh() {
    if (mounted) _load(silent: true);
  }

  Future<Statistics> _report(
    StatsRange range,
    String? account, {
    String? granularity,
  }) => widget.repository.statistics(widget.workspace.id, {
    'from': apiDate(range.from),
    'to': apiDate(range.to),
    'granularity': granularity ?? range.granularity,
    'accountId': ?account,
  });

  Future<T?> _try<T>(Future<T> future) async {
    try {
      return await future;
    } catch (_) {
      return null;
    }
  }

  /// [silent]: actualización en segundo plano; si falla no se dice nada.
  /// [moved]: solo cambió el periodo o la cuenta; el catálogo y las barras que ya
  /// se tienen siguen valiendo.
  Future<void> _load({bool silent = false, bool moved = false}) async {
    final generation = ++_generation;
    final now = _now;
    final period = _period, account = _account;
    final range = rangeOf(period, now);
    final comparison = comparisonFor(period, now);
    setState(() {
      _asOf = now;
      _loading = true;
      _error = null;
      _notice = null;
    });
    final reportFuture = _report(range, account);
    _loadBars(now, reuse: moved);
    final catalog = !moved || _view == null;
    final accountsFuture = catalog
        ? widget.finance.accounts(widget.workspace.id)
        : Future.value(_accounts);
    // Solo da color e icono: si falla, se usa la paleta.
    final categoriesFuture = catalog
        ? widget.finance
              .categories(widget.workspace.id)
              .catchError((Object _) => <Category>[])
        : Future.value(_categories);
    // El anterior entero trae el día a día para la gráfica; hasta la misma altura,
    // los totales y las categorías. Si ya terminó, son el mismo.
    final beforeFuture = _try(_report(comparison.toDate, account));
    final wholeFuture = comparison.toDate == comparison.whole
        ? beforeFuture
        : _try(_report(comparison.whole, account));
    final _View view;
    try {
      final results = await Future.wait<Object>([
        reportFuture,
        accountsFuture,
        categoriesFuture,
      ]);
      if (!mounted || generation != _generation) return;
      view = _View(
        period: period,
        account: account,
        barsEnd: _barsEnd,
        now: now,
        report: results[0] as Statistics,
      );
      final old = _view;
      // Al actualizar lo mismo, la comparación de antes vale mientras llega la
      // nueva.
      if (old != null &&
          old.period == period &&
          old.account == account &&
          old.range == view.range) {
        view
          ..before = old.before
          ..beforeWhole = old.beforeWhole;
      }
      setState(() {
        _view = view;
        _accounts = results[1] as List<Account>;
        _categories = results[2] as List<Category>;
        _loading = false;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        _failed(error, silent: silent);
      }
      return;
    }
    final before = await beforeFuture, whole = await wholeFuture;
    if (!mounted || generation != _generation) return;
    setState(() {
      view
        ..before = before ?? view.before
        ..beforeWhole = whole ?? view.beforeWhole;
    });
  }

  /// No llegó. Si ya se veía algo, se queda: el periodo y la cuenta vuelven a ser
  /// los de lo que hay en pantalla, y se avisa de lo que no se pudo cargar.
  void _failed(Object error, {required bool silent}) {
    final view = _view;
    final period = _period, account = _account, currency = _currency;
    final cause = error is ApiException ? error.message : null;
    if (view == null) {
      setState(() {
        _loading = false;
        _error = cause ?? 'No pudimos cargar las estadísticas.';
      });
      return;
    }
    // La sesión caducada o la falta de permiso se dicen tal cual.
    final blocked =
        error is ApiException && (error.status == 401 || error.status == 403);
    final moved = view.period != period || view.account != account;
    setState(() {
      _loading = false;
      if (moved) {
        final name = view.account != account
            ? 'esa cuenta'
            : '«${periodLabel(period, _asOf)}»';
        _notice = (
          message: blocked ? cause! : 'No pudimos cargar $name.',
          retry: () => _go(period, account: account, currency: currency),
        );
        _period = view.period;
        _account = view.account;
        _currency = _currencyBefore;
        _barsEnd = view.barsEnd;
        _asOf = view.now;
      } else if (!silent) {
        _notice = (
          message: blocked ? cause! : 'No pudimos actualizar las cifras.',
          retry: _load,
        );
      }
    });
    if (moved) _loadBars(view.now, reuse: true);
  }

  /// Las barras que terminan cerca del periodo elegido, con la misma cuenta. Con
  /// [reuse] no se vuelven a pedir si ya se vieron.
  Future<void> _loadBars(DateTime now, {bool reuse = false}) async {
    final span = _period.span;
    final generation = ++_barsGeneration;
    if (!span.steps) {
      _barsKey = null;
      return;
    }
    final current = periodStart(span, now);
    final end = barsEndFor(
      span,
      start: _period.start ?? current,
      current: current,
      end: _barsEnd == null || periodStart(span, _barsEnd!) != _barsEnd
          ? null
          : _barsEnd,
    );
    final starts = periodsEndingAt(span, end, span.bars);
    final last = periodEnd(span, end), today = civilDay(now);
    final range = StatsRange(starts.first, last.isAfter(today) ? today : last);
    final key =
        '${_account ?? ''}|${span.name}|${apiDate(range.from)}|${apiDate(range.to)}';
    setState(() {
      _barsEnd = end;
      _barsKey = key;
      _barsFailed = false;
      // Al actualizar, las demás tandas ya no valen; la que se ve, hasta que
      // llegue la nueva.
      if (!reuse) _barReports.removeWhere((other, _) => other != key);
    });
    if (reuse && _barReports.containsKey(key)) return;
    final report = await _try(
      _report(
        range,
        _account,
        granularity: span == StatsSpan.week ? 'week' : 'month',
      ),
    );
    if (!mounted || generation != _barsGeneration) return;
    setState(() {
      if (report != null) {
        _barReports[key] = report;
      } else {
        _barsFailed = !_barReports.containsKey(key);
      }
    });
  }

  Statistics? get _bars => _barReports[_barsKey];

  /// La moneda que se ve: la elegida; si no, la del espacio si tiene datos (en el
  /// periodo o, si está vacío, en las barras) y, en su defecto, la que más
  /// movimientos tenga.
  String _currencyFor(Statistics? report) {
    final chosen = _currency;
    if (chosen != null) return chosen;
    for (final source in [report, _bars]) {
      final totals = source?.totals ?? const <CurrencyTotals>[];
      if (totals.isEmpty) continue;
      if (totals.any((t) => t.currency == widget.workspace.currency)) break;
      return ([
        ...totals,
      ]..sort((a, b) => b.count.compareTo(a.count))).first.currency;
    }
    return _accountById(_account)?.currency ?? widget.workspace.currency;
  }

  Account? _accountById(String? id) => id == null
      ? null
      : _accounts.where((account) => account.id == id).firstOrNull;

  /// Pasa a otro periodo o a otra cuenta.
  void _go(
    StatsPeriod period, {
    required String? account,
    required String? currency,
  }) {
    if (period == _period && account == _account) return;
    Haptics.selection();
    if (!_loading) _currencyBefore = _currency;
    setState(() {
      // Otras barras (semanas en vez de meses) empiezan por las últimas.
      if (period.span != _period.span) _barsEnd = null;
      _period = period;
      _account = account;
      _currency = currency;
    });
    _load(moved: true);
  }

  void _setPeriod(StatsPeriod period) =>
      _go(period, account: _account, currency: _currency);

  void _setAccount(String? id) {
    final currency = _accountById(id)?.currency;
    _go(
      _period,
      account: id,
      // Una cuenta solo tiene su moneda: otra elegida antes la dejaría vacía.
      currency: currency == null || currency == _currency ? _currency : null,
    );
  }

  /// La barra tocada; la del periodo en curso no lleva fecha, para que siga al
  /// calendario.
  void _setStart(DateTime start) {
    final span = _period.span;
    _setPeriod(
      start == periodStart(span, _now)
          ? StatsPeriod.current(span)
          : StatsPeriod(span, start: start),
    );
  }

  Future<void> _pickRange() async {
    final range = rangeOf(_period, _asOf);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: DateTimeRange(start: range.from, end: range.to),
    );
    if (picked == null || !mounted) return;
    _setPeriod(StatsPeriod.custom(StatsRange(picked.start, picked.end)));
  }

  Future<void> _openFilters(List<String> codes, String currency) async {
    final action = await showStatisticsFilters(
      context,
      period: _period,
      periodName: periodLabel(_period, _asOf),
      accounts: _accounts,
      account: _account,
      currencies: codes,
      currency: currency,
      onPeriod: _setPeriod,
      onRange: _pickRange,
      onAccount: _setAccount,
      onCurrency: (code) => setState(() => _currency = code),
    );
    if (mounted) action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    final now = _asOf;
    final accountName = _accountById(_account)?.name;
    final currency = _currencyFor(view?.report);
    final codes = {
      for (final source in [view?.report, _bars])
        for (final total in source?.totals ?? const <CurrencyTotals>[])
          total.currency,
      ?_currency,
    }.toList()..sort();
    final label = periodLabel(_period, now);
    final notice = _notice;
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
                  selected: _period.span,
                  onSelected: (span) => _setPeriod(StatsPeriod.current(span)),
                ),
                _FilterButton(
                  label:
                      codes.length > 1 || currency != widget.workspace.currency
                      ? '$label · $currency'
                      : label,
                  onTap: () => _openFilters(codes, currency),
                ),
              ],
            ),
          ),
          // La cuenta elegida (desde su detalle o desde los filtros) se ve y se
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
          // Siempre ocupa lo mismo: cargar no mueve la pantalla.
          SizedBox(
            height: 10,
            child: _loading && view != null
                ? const Align(
                    alignment: Alignment.center,
                    child: LinearProgressIndicator(minHeight: 2),
                  )
                : null,
          ),
          if (_error != null)
            ErrorPanel(message: _error!, retry: _load)
          else ...[
            if (_period.span.steps) ..._barStrip(context, now, currency),
            if (notice != null)
              _Notice(message: notice.message, retry: notice.retry),
            if (view == null)
              const _StatsSkeleton()
            else
              // Al recargar se conserva lo anterior, atenuado, sin saltos.
              AnimatedOpacity(
                duration: motionDuration(
                  context,
                  const Duration(milliseconds: 150),
                ),
                opacity: _loading ? .5 : 1,
                child: IgnorePointer(
                  ignoring: _loading,
                  child: _content(context, view, currency),
                ),
              ),
          ],
        ],
      ),
    );
  }

  List<Widget> _barStrip(BuildContext context, DateTime now, String currency) {
    final span = _period.span;
    final current = periodStart(span, now);
    final starts = periodsEndingAt(span, _barsEnd ?? current, span.bars);
    final report = _bars;
    return [
      PeriodBars(
        span: span,
        starts: starts,
        amounts: report == null
            ? null
            : amountsByPeriod(
                span,
                starts,
                report.seriesFor(currency),
                value: _valueOf,
              ),
        selected: _period.start ?? current,
        current: current,
        currency: currency,
        now: now,
        hidden: PrivacyScope.of(context).hideTotals,
        onSelected: _setStart,
      ),
      if (_barsFailed)
        _Notice(
          message: 'No pudimos cargar las barras.',
          retry: () => _loadBars(_now),
        ),
      const SizedBox(height: 10),
    ];
  }

  Widget _content(BuildContext context, _View view, String currency) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final hidden = privacy.hideTotals;
    final report = view.report;
    final total = report.totalsFor(currency);
    if (total == null) {
      return EmptyState(
        mascot: MascotPose.think,
        title: 'No hay ingresos o gastos en este período.',
        message: view.period.span.steps
            ? 'Toca otra barra para ver un período anterior, o registra un movimiento con el botón «+».'
            : 'Prueba con otras fechas o registra un movimiento con el botón «+».',
      );
    }
    final metric = _metric;
    final income = metric == StatMetric.income;
    final kind = _kind;
    final amount = income ? total.income : total.expense;
    final comparison = view.comparison;
    final before = view.before?.totalsFor(currency);
    final amountBefore = before == null
        ? BigInt.zero
        : income
        ? before.income
        : before.expense;
    String money(BigInt value) => privacy.total(value, currency);
    _Change? change(StatMetric metric) => view.before == null
        ? null
        : _Change.of(
            metric: metric,
            current: total,
            before: before,
            phrase: comparison.phrase,
            money: money,
          );
    final rows = report.categoriesFor(currency, kind);
    final split =
        view.account == null &&
        _accounts.where((a) => a.currency == currency).length > 1;
    final byAccount = split && _byAccount;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Panel(
          children: [
            StatTrio(
              income: total.income,
              expense: total.expense,
              net: total.net,
              comparisons: {
                for (final m in StatMetric.values)
                  if (m != metric) m: change(m)?.text,
              },
              currency: currency,
              hidden: hidden,
              selected: metric,
              onSelected: (value) => setState(() => _metric = value),
            ),
            const SizedBox(height: 10),
            _ChangeLine(change(metric)),
            if (amount > BigInt.zero &&
                report.granularity == 'day' &&
                comparison.length > 1)
              _pace(context, view, currency, income: income),
          ],
        ),
        const SizedBox(height: 12),
        _Panel(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          children: [
            _BreakdownTabs(
              byAccount: byAccount,
              onChanged: split
                  ? (value) => setState(() => _byAccount = value)
                  : null,
            ),
            const SizedBox(height: 6),
            if (amount <= BigInt.zero)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
                child: Text(
                  income
                      ? 'Sin ingresos en este período.'
                      : 'Sin gastos en este período.',
                  style: muted,
                ),
              )
            else if (byAccount)
              AccountBreakdown(
                repository: widget.repository,
                workspace: widget.workspace.id,
                accounts: _accounts,
                currency: currency,
                kind: kind,
                range: view.range,
                total: amount,
                report: report,
                store: _accountTotals,
                hidden: hidden,
                onOpen: widget.onOpenMovements == null
                    ? null
                    : (account) => widget.onOpenMovements!(
                        MovementsPreset(
                          kind: kind,
                          accountId: account.id,
                          from: view.range.from,
                          to: view.range.to,
                        ),
                      ),
              )
            else
              CategoryBreakdown(
                rows: rows,
                currency: currency,
                kind: kind,
                hidden: hidden,
                previous: amountBefore > BigInt.zero
                    ? view.before!.categoriesFor(currency, kind)
                    : null,
                comparedWith: comparison.phrase,
                categories: _categories,
                limit: _allCategories ? null : _categoryLimit,
                onToggle: rows.length > _categoryLimit
                    ? () => setState(() => _allCategories = !_allCategories)
                    : null,
                // Tocar una categoría abre su detalle por nota; desde ahí se va a
                // sus movimientos.
                onDetail: (row, color) => _openCategoryNotes(
                  view: view,
                  row: row,
                  color: color,
                  kind: kind,
                  currency: currency,
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// Lo acumulado día a día contra el periodo anterior, con sus extremos y, junto
  /// a una muestra de la línea punteada, de qué periodo es.
  Widget _pace(
    BuildContext context,
    _View view,
    String currency, {
    required bool income,
  }) {
    final comparison = view.comparison;
    final whole = view.beforeWhole;
    final previous = whole == null
        ? null
        : accumulatedByDay(whole, currency, comparison.whole, value: _valueOf);
    // Sin nada en el anterior no se dibuja una línea plana en cero.
    final compared = previous != null && previous.last > BigInt.zero;
    final (start, end) = axisEnds(view.period, view.now, comparison.length);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          PaceChart(
            current: accumulatedByDay(
              view.report,
              currency,
              view.range,
              value: _valueOf,
            ),
            previous: compared ? previous : null,
            length: comparison.length,
            semanticLabel:
                '${income ? 'Ingresos acumulados' : 'Gasto acumulado'} día a día'
                '${compared ? ', comparado con ${comparison.name}' : ''}',
          ),
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(start, style: style),
                if (compared)
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CustomPaint(
                          size: const Size(17, 2),
                          painter: _DashMark(style?.color ?? Colors.grey),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            comparison.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style,
                          ),
                        ),
                      ],
                    ),
                  ),
                Text(end, style: style),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// La hoja con el reparto de una categoría por nota, con el mismo periodo,
  /// cuenta y moneda que se están viendo.
  void _openCategoryNotes({
    required _View view,
    required CategoryTotal row,
    required Color color,
    required String kind,
    required String currency,
  }) {
    final id = row.id;
    if (id == null) return;
    final range = view.range;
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
        'accountId': ?view.account,
      },
      period: formatRange(range.from, range.to),
      hidden: PrivacyScope.of(context).hideTotals,
      onOpenMovements: widget.onOpenMovements == null
          ? null
          : () => widget.onOpenMovements!(
              MovementsPreset(
                kind: kind,
                categoryId: id,
                accountId: view.account,
                from: range.from,
                to: range.to,
              ),
            ),
    );
  }
}

/// Cuánto cambió una cifra frente al periodo anterior.
/// Un trozo de la línea punteada de la gráfica, para decir de qué periodo es.
class _DashMark extends CustomPainter {
  const _DashMark(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6;
    // Los mismos trazos que la gráfica: tres de línea y cuatro de hueco.
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + 3, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashMark old) => old.color != color;
}

class _Change {
  const _Change(this.amount, this.rest, {this.good = false});

  /// «L 1,920.00 menos» (null si es igual o no hay con qué comparar) y lo que
  /// sigue: «que al 28 de noviembre».
  final String? amount;
  final String rest;

  /// Buena noticia: se gastó menos o entró más. Lo contrario no se pinta de rojo
  /// (gastar más no siempre es malo; el rojo es para lo que queda en negativo).
  final bool good;
  String get text => amount == null ? rest : '$amount $rest';

  static _Change? of({
    required StatMetric metric,
    required CurrencyTotals current,
    required CurrencyTotals? before,
    required String phrase,
    required String Function(BigInt value) money,
  }) {
    BigInt? of(CurrencyTotals? totals) => switch (metric) {
      StatMetric.expense => totals?.expense,
      StatMetric.income => totals?.income,
      StatMetric.net => totals?.net,
    };
    final now = of(current)!, then = of(before) ?? BigInt.zero;
    if (before == null || (metric != StatMetric.net && then == BigInt.zero)) {
      if (now == BigInt.zero) return null;
      final noun = switch (metric) {
        StatMetric.expense => 'gastos',
        StatMetric.income => 'ingresos',
        StatMetric.net => 'movimientos',
      };
      return _Change(null, 'Sin $noun $phrase para comparar');
    }
    final diff = now - then;
    if (diff == BigInt.zero) return _Change(null, 'Igual que $phrase');
    final more = diff > BigInt.zero;
    return _Change(
      '${money(diff.abs())} ${more ? 'más' : 'menos'}',
      'que $phrase',
      good: more != (metric == StatMetric.expense),
    );
  }
}

/// La comparación de lo elegido. Sin datos todavía ocupa lo mismo.
class _ChangeLine extends StatelessWidget {
  const _ChangeLine(this.change);
  final _Change? change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final change = this.change;
    final base = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 13.5,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Text.rich(
      TextSpan(
        children: [
          if (change?.amount case final amount?)
            TextSpan(
              text: '$amount ',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: change!.good
                    ? PistoColors.of(context).income
                    : theme.colorScheme.onSurface,
              ),
            ),
          TextSpan(text: change?.rest ?? ' '),
        ],
      ),
      style: base,
    );
  }
}

/// «Por categoría | Por cuenta», subrayada la elegida. Sin cuentas entre las que
/// repartir, solo el título.
class _BreakdownTabs extends StatelessWidget {
  const _BreakdownTabs({required this.byAccount, required this.onChanged});
  final bool byAccount;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w800,
    );
    if (onChanged == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Semantics(
          header: true,
          child: Text('Por categoría', style: style),
        ),
      );
    }
    return Wrap(
      spacing: 18,
      children: [
        for (final (account, label) in [
          (false, 'Por categoría'),
          (true, 'Por cuenta'),
        ])
          MergeSemantics(
            child: Semantics(
              button: true,
              selected: account == byAccount,
              child: Sinks(
                scale: .97,
                child: InkWell(
                  onTap: () => onChanged!(account),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Container(
                      padding: const EdgeInsets.only(bottom: 4),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: account == byAccount
                                ? scheme.onSurface
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        label,
                        style: account == byAccount
                            ? style
                            : style?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Algo que no se pudo cargar, sin quitar lo que se está viendo.
class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    container: true,
    child: Row(
      children: [
        const Icon(LucideIcons.cloudOff, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: Theme.of(context).textTheme.bodySmall),
        ),
        TextButton(onPressed: retry, child: const Text('Reintentar')),
      ],
    ),
  );
}

/// «Semana | Mes | Año» en una píldora blanca; la elegida, en tinta. Con otras
/// fechas (30 días, un rango) no hay ninguna encendida.
class _PeriodSwitch extends StatelessWidget {
  const _PeriodSwitch({required this.selected, required this.onSelected});
  final StatsSpan selected;
  final ValueChanged<StatsSpan> onSelected;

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
          for (final (index, (segment, label)) in [
            (StatsSpan.week, 'Semana'),
            (StatsSpan.month, 'Mes'),
            (StatsSpan.year, 'Año'),
          ].indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            // Con letra muy grande cada pestaña se encoge en lugar de desbordar.
            Flexible(
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  selected: segment == selected,
                  child: Sinks(
                    scale: .97,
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
                              label,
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
            ),
          ],
        ],
      ),
    );
  }
}

/// El nombre del periodo («Diciembre») y los filtros: otras fechas, la cuenta y la
/// moneda.
class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: 'Filtros',
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: Sinks(
            scale: .97,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 4,
                ),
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
                    const SizedBox(width: 6),
                    Icon(
                      LucideIcons.slidersHorizontal,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Forma del informe mientras llega: las cifras con su gráfica y el desglose,
/// cada cosa en su tarjeta. Las barras se dibujan solas.
class _StatsSkeleton extends StatelessWidget {
  const _StatsSkeleton();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando estadísticas…',
    liveRegion: true,
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Skeleton(width: 46, height: 11),
                            SizedBox(height: 10),
                            Skeleton(height: 20),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                const Skeleton(width: 210, height: 13),
                const SizedBox(height: 14),
                const Skeleton(height: 96, radius: 12),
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
                      const Skeleton(width: 40, height: 40, radius: 14),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Skeleton(width: 90.0 + i * 18, height: 12),
                            const SizedBox(height: 8),
                            const Skeleton(height: 5, radius: 3),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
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
