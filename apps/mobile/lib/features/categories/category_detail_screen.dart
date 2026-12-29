import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/theme/pisto_theme.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/detail_page.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/tinted_dot.dart';
import '../../core/widgets/whole_words.dart';
import '../movements/movement_actions.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../movements/movements_preset.dart';
import '../statistics/category_notes_sheet.dart';
import '../statistics/statistics_period.dart';
import '../statistics/statistics_repository.dart';
import '../workspaces/finance_repository.dart';
import 'category.dart';
import 'category_dot.dart';
import 'category_form.dart';
import 'category_month.dart';

/// Una categoría por dentro: lo que lleva este mes y cómo iba el anterior a estas
/// alturas, en qué se fue y sus últimos movimientos, que abren su recibo aquí mismo.
/// También se edita, se archiva y se restaura desde aquí.
class CategoryDetailScreen extends StatefulWidget {
  const CategoryDetailScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.category,
    this.existing = const [],
    this.month,
    this.statistics,
    this.movements,
    this.usage,
    this.clock,
    this.onOpenMovements,
    this.onEdited,
    this.onMoved,
    this.onRecorded,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final Category category;

  /// Todas las del espacio, para avisar al editar si ya hay otra igual.
  final List<Category> existing;

  /// Lo del mes si ya se sabe: se ve mientras llega lo último.
  final CategoryMonth? month;
  final StatisticsRepository? statistics;
  final MovementRepository? movements;
  final UsageStore? usage;
  final DateTime Function()? clock;

  /// Todos sus movimientos, en Movimientos.
  final ValueChanged<MovementsPreset>? onOpenMovements;

  /// La categoría quedó así; nulo si pudo cambiar y no se sabe cómo.
  final ValueChanged<Category?>? onEdited;

  /// Cambió algún movimiento desde aquí, o pudo cambiar.
  final VoidCallback? onMoved;

  /// Se registró un movimiento al repetir otro.
  final VoidCallback? onRecorded;

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen>
    with MovementActions {
  /// Los últimos, para reconocerlos; todos están en Movimientos.
  static const _recent = 5;
  static const _notesShown = 5;
  late Category _category = widget.category;
  late List<Category> _existing = widget.existing;
  late CategoryMonth? _month = widget.month;
  CategoryMonth? _before;
  CategoryNotes? _notes;
  MovementPage? _page;
  List<Account> _accounts = const [];
  bool _busy = false;
  bool _monthFailed = false, _notesFailed = false, _pageFailed = false;
  int _generation = 0, _categoryReads = 0;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();
  bool get _income => _category.kind == 'income';

  @override
  void initState() {
    super.initState();
    // La categoría viene de la lista, que se acaba de leer.
    _loadFigures();
  }

  static Future<T?> _attempt<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() => Future.wait([_loadFigures(), _loadCategory()]);

  Future<void> _loadFigures() async {
    final generation = ++_generation;
    bool current() => mounted && generation == _generation;
    await Future.wait([_loadMonth(current), _loadMovements(current)]);
  }

  Future<void> _loadMonth(bool Function() current) async {
    final statistics = widget.statistics;
    if (statistics == null) return;
    final now = _now, id = widget.workspace.id;
    final range = CategoryMonth.current(now);
    Future<CategoryMonth?> read(StatsRange range) => _attempt(
      () => CategoryMonth.load(
        statistics,
        id,
        range,
        currency: widget.workspace.currency,
      ),
    );
    final beforeFuture = read(CategoryMonth.before(now).toDate);
    final month = await read(range);
    if (!current()) return;
    setState(() {
      _month = month ?? _month;
      _monthFailed = month == null;
    });
    final row = _month?.of(_category.id, _category.kind).firstOrNull;
    final notesFuture = row == null
        ? Future<CategoryNotes?>.value()
        : _attempt(
            () => statistics.categoryNotes(id, {
              'from': apiDate(range.from),
              'to': apiDate(range.to),
              'kind': row.kind,
              'categoryId': _category.id,
              'currency': row.currency,
            }),
          );
    final before = await beforeFuture;
    if (current()) setState(() => _before = before ?? _before);
    final notes = await notesFuture;
    if (!current()) return;
    setState(() {
      _notesFailed = row != null && notes == null;
      if (!_notesFailed) _notes = notes;
    });
  }

  Future<void> _loadMovements(bool Function() current) async {
    final movements = widget.movements;
    if (movements == null) return;
    final accountsFuture = _attempt(
      () => widget.finance.accounts(widget.workspace.id),
    );
    final page = await _attempt(
      () => movements.movements(widget.workspace.id, {
        'limit': '$_recent',
        'offset': '0',
        'includeCancelled': 'false',
        'categoryId': _category.id,
      }),
    );
    if (!current()) return;
    setState(() {
      _page = page ?? _page;
      _pageFailed = page == null;
    });
    final accounts = await accountsFuture;
    if (current() && accounts != null) setState(() => _accounts = accounts);
  }

  Future<void> _loadCategory() async {
    final read = ++_categoryReads;
    final all = await _attempt(
      () => widget.finance.categories(widget.workspace.id),
    );
    if (!mounted || read != _categoryReads || all == null) return;
    setState(() {
      _existing = all;
      _category =
          all.where((c) => c.id == _category.id).firstOrNull ?? _category;
    });
  }

  /// La categoría quedó así; o pudo cambiar, y se mira.
  void _edited(Category? category) {
    widget.onEdited?.call(category);
    if (!mounted) return;
    if (category == null) {
      _loadCategory();
      return;
    }
    // Una lista pedida antes traería la de antes.
    _categoryReads++;
    setState(() {
      _category = category;
      _existing = [
        for (final c in _existing) c.id == category.id ? category : c,
      ];
    });
  }

  Future<void> _edit() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await showCategoryEditor(
      context,
      workspace: widget.workspace,
      repository: widget.finance,
      category: _category,
      existing: _existing,
      usage: widget.usage,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.category == null && !result.unsure) return;
    if (result.category != null) toast('Categoría guardada.');
    _edited(result.category);
  }

  /// No pregunta: no se pierde nada y se deshace desde el aviso, que sigue ahí al
  /// salir de la pantalla.
  Future<void> _setArchived(bool archived) async {
    if (_busy) return;
    _busy = true;
    if (mounted) setState(() {});
    Category? saved;
    SnackBar notice;
    try {
      saved = await widget.finance.archiveCategory(
        widget.workspace.id,
        _category.id,
        archived,
      );
      notice = SnackBar(
        content: Text(
          archived
              ? '«${saved.name}» archivada.'
              : '«${saved.name}» restaurada.',
        ),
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
    _busy = false;
    if (mounted) setState(() {});
    showNotice(notice);
    // Aunque fallara: el servidor pudo archivarla.
    _edited(saved);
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
  List<Account> get receiptAccounts => _accounts;
  @override
  Map<String, Category> get receiptCategories => {
    for (final category in _existing) category.id: category,
    _category.id: _category,
  };
  @override
  String get flightScope => 'category';
  @override
  VoidCallback? get onMovementRecorded => widget.onRecorded;
  @override
  Future<void> movementChanged() async {
    widget.onMoved?.call();
    if (mounted) await _loadFigures();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canWrite = widget.workspace.canWrite;
    final archived = _category.archived;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return PistoRefresh(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        children: [
          DetailHeader(
            title: 'Categoría de ${_income ? 'ingresos' : 'gastos'}',
            barTitle: _category.name,
            editLabel: 'Editar categoría',
            onEdit: canWrite && !archived ? _edit : null,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Opacity(
                opacity: archived ? .5 : 1,
                child: CategoryDot(category: _category, size: 52),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Semantics(
                  header: true,
                  child: WholeWords(
                    _category.name,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
              ),
            ],
          ),
          if (archived) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const DetailChip('Archivada'),
                if (canWrite)
                  FilledButton.icon(
                    style: compactButtonStyle,
                    onPressed: _busy ? null : () => _setArchived(false),
                    icon: const Icon(LucideIcons.archiveRestore, size: 18),
                    label: const Text('Restaurar categoría'),
                  ),
              ],
            ),
          ],
          if (widget.statistics != null) ..._monthSection(theme, muted),
          if (widget.movements != null) ..._movementsSection(theme, muted),
          if (canWrite && !archived) ...[
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: _busy ? null : () => _setArchived(true),
                icon: const Icon(LucideIcons.archive, size: 18),
                label: const Text('Archivar categoría'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _monthSection(ThemeData theme, TextStyle? muted) {
    final month = _month;
    if (month == null) {
      return [
        const SizedBox(height: 20),
        if (_monthFailed)
          Text(
            'No pudimos cargar lo de este mes. Desliza hacia abajo para reintentar.',
            style: muted,
          )
        else
          const ExcludeSemantics(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Skeleton(width: 190, height: 36),
            ),
          ),
      ];
    }
    final privacy = PrivacyScope.of(context);
    final hidden = privacy.hideTotals;
    final rows = month.of(_category.id, _category.kind);
    final amount = rows.firstOrNull?.amount ?? BigInt.zero;
    final currency = rows.firstOrNull?.currency ?? month.currency;
    final count = rows.fold(0, (sum, row) => sum + row.count);
    final name = formatMonthYear(_now, now: _now);
    final change = hidden ? null : _change(amount, currency);
    final others = [
      for (final row in rows.skip(1)) formatAmount(row.amount, row.currency),
    ];
    final notes = _notes;
    return [
      const SizedBox(height: 16),
      MoneyText(
        amount,
        currency,
        size: 34,
        weight: FontWeight.w800,
        color: theme.colorScheme.onSurface,
        softColor: theme.colorScheme.onSurfaceVariant,
        hidden: hidden,
        semanticsPrefix: _income ? 'Ingresado' : 'Gastado',
        spacedSymbol: true,
      ),
      const SizedBox(height: 2),
      Text(
        count > 0
            ? 'En $name · ${movementCount(count)}'
            : _income
            ? 'En $name no ha entrado nada aquí.'
            : 'En $name no has gastado nada aquí.',
        style: muted,
      ),
      if (!hidden && others.isNotEmpty)
        Text('Además, ${others.join(' y ')}', style: muted),
      if (change != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(change, style: theme.textTheme.bodyMedium),
        ),
      if (count > 0 && (notes != null || _notesFailed)) ...[
        const SizedBox(height: 24),
        _SectionTitle(_income ? 'De dónde' : 'En qué'),
        const SizedBox(height: 8),
        if (_notesFailed)
          Text(
            'No pudimos cargar el detalle. Desliza hacia abajo para reintentar.',
            style: muted,
          )
        else
          CategoryNotesList(
            notes: notes!,
            currency: currency,
            color: TintedDot.accent(
              categoryColor(_category.color),
              theme.brightness,
            ),
            hidden: hidden,
            most: _notesShown,
          ),
      ],
    ];
  }

  /// «L 310.00 más que al 28 de noviembre». Nulo si no hay con qué comparar.
  String? _change(BigInt amount, String currency) {
    final before = _before;
    if (before == null) return null;
    final then =
        before
            .of(_category.id, _category.kind)
            .where((row) => row.currency == currency)
            .firstOrNull
            ?.amount ??
        BigInt.zero;
    final phrase = CategoryMonth.before(_now).phrase;
    if (then == BigInt.zero) {
      return amount == BigInt.zero ? null : 'Nada $phrase para comparar';
    }
    final diff = amount - then;
    if (diff == BigInt.zero) return 'Igual que $phrase';
    return '${formatAmount(diff.abs(), currency)} ${diff > BigInt.zero ? 'más' : 'menos'} que $phrase';
  }

  List<Widget> _movementsSection(ThemeData theme, TextStyle? muted) {
    final page = _page;
    final hide = PrivacyScope.of(context).hideAmounts;
    final categories = receiptCategories;
    final open = widget.onOpenMovements;
    return [
      const SizedBox(height: 24),
      const _SectionTitle('Últimos movimientos'),
      const SizedBox(height: 8),
      if (page == null)
        _pageFailed
            ? Text(
                'No pudimos cargar los movimientos. Desliza hacia abajo para reintentar.',
                style: muted,
              )
            : const MovementSkeleton()
      else if (page.items.isEmpty)
        Text('Esta categoría aún no tiene movimientos.', style: muted)
      else ...[
        Material(
          color: cardColor(context),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, movement) in page.items.indexed) ...[
                if (index > 0)
                  const Divider(height: 1, indent: 66, endIndent: 14),
                MovementRow(
                  movement: movement,
                  category: movementCategory(movement, categories),
                  hideAmount: hide,
                  showCategory: false,
                  showDate: true,
                  inset: 14,
                  flightId: flightOf(movement),
                  onTap: () => openReceipt(movement),
                ),
              ],
            ],
          ),
        ),
        if (open != null && page.total > page.items.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: TextButton(
                onPressed: () => open(
                  MovementsPreset(
                    kind: _category.kind,
                    categoryId: _category.id,
                  ),
                ),
                child: Text('Ver los ${page.total} movimientos'),
              ),
            ),
          ),
      ],
    ];
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );
}
