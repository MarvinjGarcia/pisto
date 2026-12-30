import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/catalog_controller.dart';
import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/text.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/hint_banner.dart';
import '../../core/widgets/pill_segments.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/title_bar.dart';
import '../merchants/merchant.dart';
import '../movements/movement_repository.dart';
import '../movements/movements_preset.dart';
import '../statistics/statistics_repository.dart';
import '../workspaces/finance_repository.dart';
import 'category.dart';
import 'category_detail_screen.dart';
import 'category_dot.dart';
import 'category_form.dart';
import 'category_month.dart';
import 'category_organizer.dart';
import 'category_suggestions.dart';
import '../../core/widgets/pressable.dart';
import '../../core/motion/staggered_entry.dart';

/// En qué se va el dinero y de dónde viene: las categorías de gastos o de ingresos
/// con lo que lleva cada una este mes, de más a menos. Tocar una la abre
/// ([CategoryDetailScreen]); las archivadas van plegadas al final.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({
    super.key,
    required this.repository,
    required this.workspace,
    this.statistics,
    this.movements,
    this.usage,
    this.clock,
    this.onOpenMovements,
    this.onChanged,
    this.onRecorded,
  });
  final FinanceRepository repository;
  final Workspace workspace;

  /// Sin él la lista va por nombre y sin importes.
  final StatisticsRepository? statistics;
  final MovementRepository? movements;
  final UsageStore? usage;
  final DateTime Function()? clock;

  /// Los movimientos de una categoría, en Movimientos.
  final ValueChanged<MovementsPreset>? onOpenMovements;

  /// Algo cambió aquí, o pudo cambiar.
  final VoidCallback? onChanged;

  /// Se registró un movimiento al repetir otro.
  final VoidCallback? onRecorded;
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  /// La primera vez que hay datos, las partes de la lista llegan una tras otra.
  final _arrival = FirstArrival();

  /// Lo que se espera a las cifras del mes con las categorías ya aquí: enseñarlas
  /// antes las cambiaría de sitio bajo el dedo.
  static const _patience = Duration(seconds: 3);
  late final CatalogController<Category> _catalog;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  CategoryMonth? _month;
  int _monthReads = 0;
  bool _settled = false, _monthFailed = false;
  String _kind = 'expense';
  bool _searching = false, _editing = false;

  /// Las archivadas a la vista; nulo hasta que se toque su línea: entonces solo se
  /// ven si no hay otra cosa.
  bool? _archived;

  /// Las que se dejaron sin icono a propósito.
  Set<String> _plain = const {};

  DateTime get _now => widget.clock?.call() ?? DateTime.now();
  bool get _loading => _catalog.loading || !_settled;
  bool get _busy => _loading || _editing;

  @override
  void initState() {
    super.initState();
    _catalog = CatalogController(
      () => widget.repository.categories(widget.workspace.id),
    );
    _catalog.load();
    _readPlain();
    _readMonth().timeout(_patience, onTimeout: () {}).whenComplete(() {
      if (mounted) setState(() => _settled = true);
    });
  }

  @override
  void dispose() {
    _catalog.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _readPlain() async {
    final plain = await widget.usage?.plainCategories(widget.workspace.id);
    if (mounted && plain != null) setState(() => _plain = plain);
  }

  Future<void> _readMonth() async {
    final statistics = widget.statistics;
    if (statistics == null) return;
    final read = ++_monthReads;
    CategoryMonth? month;
    try {
      month = await CategoryMonth.load(
        statistics,
        widget.workspace.id,
        CategoryMonth.current(_now),
        currency: widget.workspace.currency,
      );
    } catch (_) {
      /* La lista sirve igual; se dice que faltan las cifras. */
    }
    if (!mounted || read != _monthReads) return;
    setState(() {
      _month = month ?? _month;
      _monthFailed = month == null;
    });
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// Vuelve a pedirlo todo; si falla se queda lo que había, y se dice.
  Future<void> _reload() async {
    await Future.wait([_catalog.load(), _readMonth()]);
    if (mounted && _catalog.failure != null) _toast(_catalog.failure!);
  }

  /// Algo cambió, o pudo cambiar. Lo que ya se sabe ([updated]) se ve al momento; el
  /// resto se pone al día en silencio.
  void _changed([Category? updated]) {
    widget.onChanged?.call();
    if (!mounted) return;
    if (updated != null) _catalog.put(updated, (c) => c.id == updated.id);
    _catalog.load();
  }

  Future<void> _create({String? name}) async {
    if (_busy || !widget.workspace.canWrite) return;
    setState(() => _editing = true);
    final result = await showCategoryEditor(
      context,
      workspace: widget.workspace,
      repository: widget.repository,
      existing: _catalog.items,
      name: name,
      usage: widget.usage,
    );
    if (!mounted) return;
    setState(() => _editing = false);
    final saved = result.category;
    if (saved != null) {
      setState(() => _kind = saved.kind);
      _closeSearch();
      _changed(saved);
      _toast(result.restored ? 'Categoría restaurada.' : 'Categoría creada.');
      await _readPlain();
    } else if (result.unsure) {
      _changed();
    }
  }

  Future<void> _open(Category category) async {
    var moved = false;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PistoPage(
          child: CategoryDetailScreen(
            workspace: widget.workspace,
            finance: widget.repository,
            category: category,
            existing: _catalog.items,
            month: _month,
            statistics: widget.statistics,
            movements: widget.movements,
            usage: widget.usage,
            clock: widget.clock,
            onOpenMovements: widget.onOpenMovements,
            onRecorded: widget.onRecorded,
            onEdited: _changed,
            onMoved: () {
              moved = true;
              widget.onChanged?.call();
            },
          ),
        ),
      ),
    );
    if (!mounted) return;
    await _readPlain();
    // Corregir o cancelar un movimiento desde ahí cambia lo del mes.
    if (moved) await _readMonth();
  }

  Future<void> _organize() async {
    if (_busy || !widget.workspace.canWrite) return;
    setState(() => _editing = true);
    final result = await Navigator.of(context).push<CategoriesOrganized>(
      MaterialPageRoute(
        builder: (_) => CategoryOrganizerScreen(
          workspace: widget.workspace,
          repository: widget.repository,
          onSaved: (category) =>
              _catalog.put(category, (c) => c.id == category.id),
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _editing = false);
    // Mirar y salir no cambia nada.
    if (result == null) return;
    _changed();
    final (:applied, :left) = result;
    if (applied > 0) {
      _toast(
        left > 0
            ? 'Se ${applied == 1 ? 'actualizó' : 'actualizaron'} $applied de ${applied + left} categorías.'
            : applied == 1
            ? 'Se actualizó 1 categoría.'
            : 'Se actualizaron $applied categorías.',
      );
    }
  }

  /// Se quedan como están: el aviso no vuelve por ellas.
  Future<void> _keepPlain(List<Category> pending) async {
    final ids = [for (final category in pending) category.id];
    setState(() => _plain = {..._plain, ...ids});
    await widget.usage?.addPlainCategories(widget.workspace.id, ids);
  }

  void _openSearch() {
    setState(() => _searching = true);
    _searchFocus.requestFocus();
  }

  void _closeSearch() => setState(() {
    _searching = false;
    _search.clear();
  });

  @override
  Widget build(BuildContext context) => PopScope(
    // «Atrás» con el buscador abierto lo cierra; la pantalla sigue.
    canPop: !_searching,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _closeSearch();
    },
    child: ListenableBuilder(
      listenable: _catalog,
      builder: (context, _) {
        final canWrite = widget.workspace.canWrite;
        final all = _catalog.items;
        final ready = !_loading && _catalog.error == null;
        return PistoRefresh(
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            children: _arrival.wrap(ready, [
              ScreenTitle(
                'Categorías',
                subtitle: canWrite ? null : 'Solo lectura',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ready && (all.length > 8 || _searching))
                      IconButton(
                        tooltip: _searching
                            ? 'Cerrar búsqueda'
                            : 'Buscar categoría',
                        onPressed: _searching ? _closeSearch : _openSearch,
                        icon: Icon(
                          _searching ? LucideIcons.x : LucideIcons.search,
                        ),
                      ),
                    if (canWrite)
                      IconButton.filled(
                        tooltip: 'Nueva categoría',
                        onPressed: _busy || !ready ? null : () => _create(),
                        icon: const Icon(LucideIcons.plus),
                      ),
                  ],
                ),
              ),
              if (_catalog.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ErrorPanel(message: _catalog.error!, retry: _reload),
                )
              else if (_loading)
                const _CategoriesSkeleton()
              else if (all.isEmpty)
                EmptyState(
                  mascot: MascotPose.think,
                  title: 'Aún no tienes categorías',
                  message: 'Las categorías te dicen en qué gastas y de dónde viene tu dinero: comida, transporte, salario…',
                  actionLabel: canWrite ? 'Crear mi primera categoría' : null,
                  onAction: canWrite ? () => _create() : null,
                )
              else if (_searching)
                ..._results(all)
              else
                ..._list(all),
            ]),
          ),
        );
      },
    ),
  );

  Widget _row(Category category) => _CategoryRow(
    category: category,
    totals: _month?.of(category.id, category.kind) ?? const [],
    onTap: () => _open(category),
  );

  List<Widget> _list(List<Category> all) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final month = _month;
    final pending = !widget.workspace.canWrite
        ? const <Category>[]
        : [
            for (final c in all)
              if (!c.archived &&
                  needsPresentation(c) &&
                  merchantOfCategory(c) == null &&
                  !_plain.contains(c.id))
                c,
          ];
    final mine = all.where((c) => c.kind == _kind).toList()
      ..sort((a, b) => normalizeText(a.name).compareTo(normalizeText(b.name)));
    final open = mine.where((c) => !c.archived).toList();
    final archived = mine.where((c) => c.archived).toList();
    final showArchived = _archived ?? open.isEmpty;
    bool moved(Category c) => month?.of(c.id, c.kind).isNotEmpty ?? false;
    final used = open.where(moved).toList()
      ..sort((a, b) {
        final order = month!
            .amount(b.id, b.kind)
            .compareTo(month.amount(a.id, a.kind));
        return order != 0
            ? order
            : normalizeText(a.name).compareTo(normalizeText(b.name));
      });
    final idle = open.where((c) => !moved(c)).toList();
    final none = month?.of(null, _kind) ?? const <CategoryTotal>[];
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    String? total(String kind) =>
        month == null ? null : privacy.total(month.total(kind), month.currency);
    final name = formatMonthYear(_now, now: _now);
    return [
      const SizedBox(height: 16),
      PillSegments<String>(
        label: 'Tipo de categoría',
        selected: _kind,
        onSelected: (kind) => setState(() {
          _kind = kind;
          _archived = null;
        }),
        segments: [
          PillSegment('expense', 'Gastos', detail: total('expense')),
          PillSegment('income', 'Ingresos', detail: total('income')),
        ],
      ),
      if (_monthFailed && month == null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'No pudimos cargar lo de este mes. Desliza hacia abajo para reintentar.',
            style: muted,
          ),
        ),
      if (pending.isNotEmpty) ...[
        const SizedBox(height: 12),
        HintBanner(
          title: pending.length == 1
              ? '1 categoría sin icono propio'
              : '${pending.length} categorías sin icono propio',
          message: 'Te proponemos uno según su nombre.',
          onTap: _editing ? null : _organize,
          onDismiss: () => _keepPlain(pending),
          dismissLabel: pending.length == 1 ? 'Dejarla así' : 'Dejarlas así',
        ),
      ],
      if (open.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Text(
            archived.isEmpty
                ? 'No tienes categorías de ${_kind == 'income' ? 'ingresos' : 'gastos'}.'
                : 'Las que tienes están archivadas.',
          ),
        ),
      if (used.isNotEmpty || none.isNotEmpty) ...[
        _GroupTitle('En $name'),
        _Card([
          for (final category in used) _row(category),
          if (none.isNotEmpty) _CategoryRow(category: null, totals: none),
        ]),
      ],
      if (idle.isNotEmpty) ...[
        if (month != null)
          _GroupTitle(
            used.isEmpty && none.isEmpty
                ? 'Sin movimientos en $name'
                : 'Sin usar en $name',
          )
        else
          const SizedBox(height: 16),
        _Card([for (final category in idle) _row(category)]),
      ],
      if (archived.isNotEmpty) ...[
        const SizedBox(height: 12),
        _ArchivedLine(
          count: archived.length,
          open: showArchived,
          onTap: () => setState(() => _archived = !showArchived),
        ),
        AnimatedSize(
          duration: motionDuration(context, PistoMotion.standard),
          curve: PistoMotion.curve,
          alignment: Alignment.topCenter,
          child: showArchived
              ? _Card([for (final category in archived) _row(category)])
              : const SizedBox(width: double.infinity),
        ),
      ],
    ];
  }

  /// Lo que se busca, en todas a la vez: las de los dos tipos y las archivadas.
  List<Widget> _results(List<Category> all) {
    final text = _search.text.trim();
    final words = normalizeText(text)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    final found = [
      for (final c in all)
        if (words.every((w) => normalizeText(c.name).contains(w))) c,
    ];
    final groups = {
      'Gastos': found.where((c) => !c.archived && c.kind == 'expense').toList(),
      'Ingresos': found
          .where((c) => !c.archived && c.kind == 'income')
          .toList(),
      'Archivadas': found.where((c) => c.archived).toList(),
    };
    final title = text.isEmpty
        ? text
        : text[0].toUpperCase() + text.substring(1);
    return [
      const SizedBox(height: 12),
      TextField(
        controller: _search,
        focusNode: _searchFocus,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          hintText: 'Buscar categoría',
          prefixIcon: Icon(LucideIcons.search),
        ),
      ),
      if (found.isEmpty)
        EmptyState(
          compact: true,
          title: 'No hay ninguna con «$text»',
          message: 'Tampoco entre las archivadas.',
          actionLabel: widget.workspace.canWrite ? 'Crear «$title»' : null,
          onAction: widget.workspace.canWrite
              ? () => _create(name: title)
              : null,
        ),
      for (final MapEntry(key: name, value: rows) in groups.entries)
        if (rows.isNotEmpty) ...[
          _GroupTitle(name),
          _Card([for (final category in rows) _row(category)]),
        ],
    ];
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
    ),
  );
}

/// Filas en una sola tarjeta, con una línea entre ellas a la altura del nombre.
class _Card extends StatelessWidget {
  const _Card(this.rows);
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
    color: cardColor(context),
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const Divider(height: 1, indent: 66, endIndent: 14),
          row,
        ],
      ],
    ),
  );
}

/// Una categoría y lo que lleva este mes. Con letra grande el importe baja bajo el
/// nombre, para que ninguno de los dos se corte. Sin [category], lo que se anotó
/// sin ninguna: no hay nada que abrir.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.totals,
    this.onTap,
  });
  final Category? category;
  final List<CategoryTotal> totals;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final large = largeText(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final count = totals.fold(0, (sum, row) => sum + row.count);
    final detail = [
      if (category?.archived ?? false) 'Archivada',
      if (count > 0) movementCount(count),
      // Lo de otra moneda no se suma: se dice aparte.
      if (!privacy.hideTotals)
        for (final row in totals.skip(1))
          'más ${formatAmount(row.amount, row.currency)}',
    ].join(' · ');
    final amount = totals.isEmpty
        ? null
        : Text(
            privacy.total(totals.first.amount, totals.first.currency),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: Sinks(
          scale: .97,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Row(
                  children: [
                    Opacity(
                      opacity: category?.archived ?? false ? .5 : 1,
                      child: CategoryDot(category: category),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            category?.name ?? 'Sin categoría',
                            maxLines: large ? null : 2,
                            overflow: large ? null : TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (detail.isNotEmpty) Text(detail, style: muted),
                          if (large) ?amount,
                        ],
                      ),
                    ),
                    if (!large && amount != null) ...[
                      const SizedBox(width: 12),
                      amount,
                    ],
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

/// Las archivadas, en una sola línea que las abre.
class _ArchivedLine extends StatelessWidget {
  const _ArchivedLine({
    required this.count,
    required this.open,
    required this.onTap,
  });
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      expanded: open,
      child: Sinks(
        scale: .97,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Icon(LucideIcons.archive, size: 17, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    count == 1 ? '1 archivada' : '$count archivadas',
                    style: theme.textTheme.bodyMedium?.copyWith(color: color),
                  ),
                ),
                AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: motionDuration(context, PistoMotion.standard),
                  child: Icon(LucideIcons.chevronDown, size: 18, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La forma de la lista mientras llega.
class _CategoriesSkeleton extends StatelessWidget {
  const _CategoriesSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando categorías',
    liveRegion: true,
    child: ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Skeleton(height: 56, radius: 16),
            const SizedBox(height: 28),
            SkeletonPanel(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Column(
                children: [
                  for (var i = 0; i < 6; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          const Skeleton(height: 40, circle: true),
                          const SizedBox(width: 12),
                          Skeleton(width: 90.0 + (i % 3) * 34),
                          const Spacer(),
                          const Skeleton(width: 64),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
