import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../accounts/account_picker.dart';
import '../accounts/account_style.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../statistics/statistics_period.dart' show formatRange;
import '../workspaces/finance_repository.dart';
import 'movement_category_picker.dart';
import 'movements_preset.dart';
import '../../core/motion/sheets.dart';
import '../../core/widgets/pressable.dart';

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

/// Lo que limita la lista de Movimientos: búsqueda, tipo, fechas, cuenta,
/// categoría y si se ven los anulados. Dos iguales piden lo mismo al servidor.
@immutable
class MovementFilters {
  const MovementFilters({
    this.query = '',
    this.kind,
    this.account,
    this.category,
    this.from,
    this.to,
    this.cancelled = false,
  });

  MovementFilters.preset(MovementsPreset preset)
    : this(
        kind: preset.kind,
        account: preset.accountId,
        category: preset.categoryId,
        from: preset.from,
        to: preset.to,
      );

  /// Texto buscado (nota, categoría o cuenta); vacío = sin búsqueda.
  final String query;
  final String? kind, account, category;

  /// Fechas civiles locales, ambas incluidas.
  final DateTime? from, to;

  /// Con los anulados a la vista.
  final bool cancelled;

  bool get dated => from != null || to != null;

  /// Hay algún filtro puesto en la fila de chips.
  bool get chips =>
      kind != null || dated || account != null || category != null || cancelled;

  /// Hay algo que limita la lista.
  bool get any => chips || query.isNotEmpty;

  MovementFilters withQuery(String value) => _with(query: value);
  MovementFilters withAccount(String? id) => _with(account: () => id);
  MovementFilters withCategory(String? id) => _with(category: () => id);
  MovementFilters withCancelled(bool value) => _with(cancelled: value);
  MovementFilters withDates(DateTime? from, DateTime? to) =>
      _with(from: () => from, to: () => to);

  /// Cambia el tipo. [keepCategory] en falso suelta la categoría elegida: una
  /// de gastos no puede dar ingresos.
  MovementFilters withKind(String? kind, {bool keepCategory = true}) =>
      _with(kind: () => kind, category: keepCategory ? null : () => null);

  MovementFilters _with({
    String? query,
    String? Function()? kind,
    String? Function()? account,
    String? Function()? category,
    DateTime? Function()? from,
    DateTime? Function()? to,
    bool? cancelled,
  }) => MovementFilters(
    query: query ?? this.query,
    kind: kind == null ? this.kind : kind(),
    account: account == null ? this.account : account(),
    category: category == null ? this.category : category(),
    from: from == null ? this.from : from(),
    to: to == null ? this.to : to(),
    cancelled: cancelled ?? this.cancelled,
  );

  /// Los parámetros de la API, desde el movimiento número [offset]. «Hasta»
  /// incluye el día entero: se pide lo anterior a la medianoche siguiente.
  Map<String, String> toQuery(int offset) => {
    'offset': '$offset',
    'includeCancelled': '$cancelled',
    if (query.isNotEmpty) 'q': query,
    'kind': ?kind,
    'accountId': ?account,
    'categoryId': ?category,
    if (from != null) 'from': _day(from!).toUtc().toIso8601String(),
    if (to != null)
      'to': DateTime(
        to!.year,
        to!.month,
        to!.day + 1,
      ).toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is MovementFilters &&
      other.query == query &&
      other.kind == kind &&
      other.account == account &&
      other.category == category &&
      other.from == from &&
      other.to == to &&
      other.cancelled == cancelled;

  @override
  int get hashCode =>
      Object.hash(query, kind, account, category, from, to, cancelled);
}

/// Rangos que se piden casi siempre, para no abrir el calendario.
List<(String, DateTime, DateTime)> quickDateRanges(DateTime now) {
  final today = _day(now);
  return [
    ('Hoy', today, today),
    (
      'Esta semana',
      DateTime(today.year, today.month, today.day - (today.weekday - 1)),
      today,
    ),
    ('Este mes', DateTime(today.year, today.month), today),
    (
      'Mes anterior',
      DateTime(today.year, today.month - 1),
      DateTime(today.year, today.month, 0),
    ),
    ('30 días', DateTime(today.year, today.month, today.day - 29), today),
  ];
}

/// Cómo se nombra un rango en su chip: por su atajo («Este mes»), por el mes si
/// es uno completo («Octubre») o por sus fechas.
String dateRangeLabel(DateTime? from, DateTime? to, {DateTime? now}) {
  final today = now ?? DateTime.now();
  if (from == null && to == null) return 'Fecha';
  if (from == null) return 'Hasta ${formatDay(to!, now: today)}';
  if (to == null) return 'Desde ${formatDay(from, now: today)}';
  for (final (label, start, end) in quickDateRanges(today)) {
    if (_day(from) == start && _day(to) == end) return label;
  }
  final wholeMonth =
      _day(from) == DateTime(from.year, from.month) &&
      _day(to) == DateTime(from.year, from.month + 1, 0);
  return wholeMonth
      ? capitalized(formatMonthYear(from, now: today))
      : formatRange(from, to);
}

/// «diciembre» → «Diciembre».
String capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

typedef DateFilter = ({DateTime? from, DateTime? to});

/// Elegir las fechas: un toque en un rango lo aplica. Devuelve `null` si se
/// cierra sin elegir.
Future<DateFilter?> showDateFilter(
  BuildContext context, {
  required DateTime? from,
  required DateTime? to,
}) => showPistoSheet<DateFilter>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _DateFilterSheet(from: from, to: to),
);

/// Los tipos por los que se puede filtrar, y cómo se llaman en la lista.
const _kinds = [
  (null, 'Todos'),
  ('expense', 'Gastos'),
  ('income', 'Ingresos'),
  ('transfer', 'Transferencias'),
];

ValueKey<String> movementKindKey(String? kind) =>
    ValueKey<String>('movements-kind-${kind ?? 'all'}');

/// Elegir el tipo de movimiento. Devuelve `null` si se cierra sin elegir.
Future<({String? kind})?> showKindFilter(
  BuildContext context, {
  required String? selected,
}) => showPistoSheet<({String? kind})>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => _ChoiceSheet(
    title: 'Tipo',
    children: [
      for (final (kind, label) in _kinds)
        _ChoiceRow(
          key: movementKindKey(kind),
          label: label,
          selected: kind == selected,
          onTap: () => Navigator.pop(context, (kind: kind)),
        ),
    ],
  ),
);

/// Una hoja corta con opciones de un toque.
class _ChoiceSheet extends StatelessWidget {
  const _ChoiceSheet({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          ...children,
        ],
      ),
    ),
  );
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    super.key,
    required this.label,
    this.detail,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Sinks(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                SizedBox(
                  width: 30,
                  child: selected
                      ? const Align(
                          alignment: Alignment.centerRight,
                          child: Icon(LucideIcons.check, size: 20),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateFilterSheet extends StatelessWidget {
  const _DateFilterSheet({required this.from, required this.to});
  final DateTime? from, to;

  Future<void> _pickRange(BuildContext context) async {
    final today = _day(DateTime.now());
    final start = from ?? to ?? today, end = to ?? from ?? today;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: DateTimeRange(start: start, end: end),
    );
    if (picked != null && context.mounted) {
      Navigator.pop<DateFilter>(context, (from: picked.start, to: picked.end));
    }
  }

  @override
  Widget build(BuildContext context) {
    final quick = quickDateRanges(DateTime.now());
    final chosen = quick.indexWhere(
      (range) =>
          from != null &&
          to != null &&
          _day(from!) == range.$2 &&
          _day(to!) == range.$3,
    );
    final own = chosen < 0 && (from != null || to != null);
    void choose(DateTime? from, DateTime? to) =>
        Navigator.pop<DateFilter>(context, (from: from, to: to));
    return _ChoiceSheet(
      title: 'Fecha',
      children: [
        _ChoiceRow(
          label: 'Todas las fechas',
          selected: from == null && to == null,
          onTap: () => choose(null, null),
        ),
        for (final (index, (label, start, end)) in quick.indexed)
          _ChoiceRow(
            label: label,
            detail: formatRange(start, end),
            selected: index == chosen,
            onTap: () => choose(start, end),
          ),
        _ChoiceRow(
          label: 'Otro rango…',
          detail: own ? dateRangeLabel(from, to) : null,
          selected: own,
          onTap: () => _pickRange(context),
        ),
      ],
    );
  }
}

ValueKey<String> movementFilterKey(String name) =>
    ValueKey<String>('movements-filter-$name');

ValueKey<String> movementFilterClearKey(String name) =>
    ValueKey<String>('movements-filter-$name-clear');

/// La lupa que abre y cierra la búsqueda.
const movementSearchKey = ValueKey<String>('movements-search');

/// Todo lo que acota la lista, en una sola fila: la lupa y los filtros de tipo,
/// fecha, cuenta, categoría y anulados. Cada filtro dice qué tiene puesto y se
/// quita con su «×»; los puestos van delante, para que se vean sin deslizar.
class MovementFilterBar extends StatefulWidget {
  const MovementFilterBar({
    super.key,
    required this.filters,
    required this.accounts,
    required this.categories,
    required this.frequentCategories,
    required this.catalogReady,
    required this.onChanged,
    required this.searching,
    required this.onSearch,
  });

  /// El campo de búsqueda está abierto; tocar la lupa lo abre o lo cierra.
  final bool searching;
  final VoidCallback onSearch;
  final MovementFilters filters;
  final List<Account> accounts;
  final List<Category> categories;

  /// Las que más salen en la lista, para ofrecerlas primero.
  final Map<String, int> frequentCategories;

  /// Espera a que lleguen cuentas y categorías (o las vuelve a pedir si
  /// fallaron). Falso si no se pudo.
  final Future<bool> Function() catalogReady;
  final ValueChanged<MovementFilters> onChanged;

  @override
  State<MovementFilterBar> createState() => _MovementFilterBarState();
}

class _MovementFilterBarState extends State<MovementFilterBar> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(MovementFilterBar old) {
    super.didUpdateWidget(old);
    if (old.filters == widget.filters) return;
    // Lo recién puesto queda delante: se vuelve al principio de la fila.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _scroll.offset == 0) return;
      if (reduceMotion(context)) {
        _scroll.jumpTo(0);
      } else {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _change(MovementFilters next) {
    Haptics.selection();
    widget.onChanged(next);
  }

  Future<void> _pickKind() async {
    final picked = await showKindFilter(context, selected: widget.filters.kind);
    if (picked != null && mounted) _setKind(picked.kind);
  }

  /// Cambia el tipo, y suelta la categoría si no puede ser de ese tipo.
  void _setKind(String? kind) {
    final filters = widget.filters;
    final category = widget.categories
        .where((c) => c.id == filters.category)
        .firstOrNull;
    _change(
      filters.withKind(
        kind,
        keepCategory:
            kind == null ||
            kind != 'transfer' && (category == null || category.kind == kind),
      ),
    );
  }

  Future<void> _pickDates() async {
    final picked = await showDateFilter(
      context,
      from: widget.filters.from,
      to: widget.filters.to,
    );
    if (picked != null && mounted) {
      _change(widget.filters.withDates(picked.from, picked.to));
    }
  }

  Future<void> _pickAccount() async {
    if (!await widget.catalogReady() || !mounted) return;
    final accounts = [
      ...widget.accounts.where((a) => !a.archived),
      ...widget.accounts.where((a) => a.archived),
    ];
    final id = await showAccountPicker(
      context,
      title: 'Cuenta',
      accounts: accounts,
      selected: widget.filters.account,
    );
    if (id != null && mounted) _change(widget.filters.withAccount(id));
  }

  /// Las del tipo elegido; sin tipo, todas. Cuando una de gastos y otra de
  /// ingresos se llaman igual, la de ingresos lo dice.
  List<Category> get _options {
    final kind = widget.filters.kind;
    final uses = widget.frequentCategories;
    final spending = {
      for (final c in widget.categories)
        if (c.kind == 'expense') c.name.trim().toLowerCase(),
    };
    String named(Category c) => [
      c.name,
      if (kind == null &&
          c.kind == 'income' &&
          spending.contains(c.name.trim().toLowerCase()))
        '(ingreso)',
      if (c.archived) '(archivada)',
    ].join(' ');
    return [
      for (final c in widget.categories)
        if (kind == null || c.kind == kind)
          Category(
            id: c.id,
            name: named(c),
            kind: c.kind,
            color: c.color,
            icon: c.icon,
            archived: c.archived,
          ),
    ]..sort((a, b) {
      final byUse = (uses[b.id] ?? 0).compareTo(uses[a.id] ?? 0);
      return byUse != 0
          ? byUse
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  Future<void> _pickCategory() async {
    if (!await widget.catalogReady() || !mounted) return;
    final id = await showCategoryPicker(
      context,
      categories: _options,
      frequentIds: widget.frequentCategories.keys.toSet(),
      selected: widget.filters.category,
    );
    if (id != null && mounted) _change(widget.filters.withCategory(id));
  }

  @override
  Widget build(BuildContext context) {
    final filters = widget.filters;
    final account = widget.accounts
        .where((a) => a.id == filters.account)
        .firstOrNull;
    final category = widget.categories
        .where((c) => c.id == filters.category)
        .firstOrNull;
    final pills = <(bool, Widget)>[
      (
        filters.kind != null,
        _FilterPill(
          name: 'tipo',
          label: filters.kind == null
              ? 'Tipo'
              : _kinds.firstWhere((k) => k.$1 == filters.kind).$2,
          active: filters.kind != null,
          onTap: _pickKind,
          onClear: () => _setKind(null),
        ),
      ),
      (
        filters.dated,
        _FilterPill(
          name: 'fecha',
          label: dateRangeLabel(filters.from, filters.to),
          active: filters.dated,
          onTap: _pickDates,
          onClear: () => _change(filters.withDates(null, null)),
        ),
      ),
      (
        filters.account != null,
        _FilterPill(
          name: 'cuenta',
          label: account?.name ?? 'Cuenta',
          active: filters.account != null,
          leading: account == null
              ? null
              : Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: accountDisplayColor(account.kind, account.color),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.surface,
                      width: 1.5,
                    ),
                  ),
                ),
          onTap: _pickAccount,
          onClear: () => _change(filters.withAccount(null)),
        ),
      ),
      // Una transferencia no tiene categoría.
      if (filters.kind != 'transfer')
        (
          filters.category != null,
          _FilterPill(
            name: 'categoría',
            label: category?.name ?? 'Categoría',
            active: filters.category != null,
            leading: category == null
                ? null
                : CategoryDot(
                    category: movementCategoryPresentation(category),
                    size: 22,
                  ),
            onTap: _pickCategory,
            onClear: () => _change(filters.withCategory(null)),
          ),
        ),
      (
        filters.cancelled,
        _FilterPill(
          name: 'anulados',
          label: filters.cancelled ? 'Con anulados' : 'Anulados',
          active: filters.cancelled,
          menu: false,
          onTap: () => _change(filters.withCancelled(!filters.cancelled)),
          onClear: () => _change(filters.withCancelled(false)),
        ),
      ),
    ];
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        spacing: 8,
        children: [
          _SearchButton(open: widget.searching, onTap: widget.onSearch),
          for (final (active, pill) in pills)
            if (active) pill,
          for (final (active, pill) in pills)
            if (!active) pill,
        ],
      ),
    );
  }
}

/// La lupa: en blanco, o en tinta mientras se busca.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.open, required this.onTap})
    : super(key: movementSearchKey);
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: open ? 'Cerrar búsqueda' : 'Buscar',
      child: Semantics(
        button: true,
        child: Sinks(
          child: Material(
            color: open ? scheme.onSurface : scheme.surfaceContainerLowest,
            shape: CircleBorder(
              side: open
                  ? BorderSide.none
                  : BorderSide(color: scheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 44,
                child: Icon(
                  LucideIcons.search,
                  size: 19,
                  color: open ? scheme.surface : scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un filtro: en blanco y con flecha si está libre; en tinta, con lo elegido y
/// su «×», si está puesto. Tocar el nombre abre las opciones; la «×» lo quita.
class _FilterPill extends StatelessWidget {
  _FilterPill({
    required this.name,
    required this.label,
    required this.active,
    required this.onTap,
    required this.onClear,
    this.leading,
    this.menu = true,
  }) : super(key: movementFilterKey(name));

  final String name, label;
  final bool active;
  final Widget? leading;

  /// Abre una lista de opciones (lleva flecha); si no, solo se pone y se quita.
  final bool menu;
  final VoidCallback onTap, onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = active ? scheme.surface : scheme.onSurface;
    return Material(
      color: active ? scheme.onSurface : scheme.surfaceContainerLowest,
      shape: StadiumBorder(
        side: active
            ? BorderSide.none
            : BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, maxWidth: 260),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Semantics(
                button: true,
                selected: active,
                label: active ? 'Filtro de $name: $label' : 'Filtrar por $name',
                excludeSemantics: true,
                onTap: onTap,
                child: Sinks(
                  child: InkWell(
                    onTap: onTap,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: EdgeInsets.only(
                        left: 16,
                        right: active ? 4 : 14,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (leading != null) ...[
                            leading!,
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: ink,
                              ),
                            ),
                          ),
                          if (!active && menu) ...[
                            const SizedBox(width: 6),
                            Icon(
                              LucideIcons.chevronDown,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (active)
              Semantics(
                button: true,
                label: 'Quitar filtro de $name',
                excludeSemantics: true,
                onTap: onClear,
                child: Sinks(
                  child: InkWell(
                    key: movementFilterClearKey(name),
                    onTap: onClear,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 13, 14, 13),
                      child: Icon(LucideIcons.x, size: 18, color: ink),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
