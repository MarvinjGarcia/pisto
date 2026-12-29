import 'package:flutter/material.dart';

import '../../core/charts/chart_colors.dart';
import '../../core/charts/chart_format.dart';
import '../../core/charts/donut.dart';
import '../../core/money_format.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/widgets/tinted_dot.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../categories/category_presentation.dart';
import 'ranked_row.dart';
import 'statistics_repository.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/pressable.dart';

/// Reparto por categoría.
///
/// - Completo (Estadísticas, «Por categoría»): la lista de mayor a menor, cada una
///   con su ficha, su importe, una barra del mismo color que la ficha con su parte
///   del total, su porcentaje y cuánto cambió. Las que no caben en [limit] se
///   resumen en un renglón. No lleva dona: la lista ya da nombre, proporción e
///   importe exacto, y es la que lleva al detalle.
/// - Compacto: dona con las cinco mayores más «Otras» y su leyenda.
class CategoryBreakdown extends StatefulWidget {
  const CategoryBreakdown({
    super.key,
    required this.rows,
    required this.currency,
    required this.kind,
    this.previous,
    this.comparedWith = 'antes',
    this.categories = const [],
    this.hidden = false,
    this.compact = false,
    this.limit,
    this.onToggle,
    this.onSelect,
    this.onDetail,
  });

  /// Categorías de una moneda y tipo, de mayor a menor importe.
  final List<CategoryTotal> rows;
  final String currency, kind;

  /// Las mismas categorías en el periodo con que se compara; null si no se sabe
  /// (aún no llega, falló o no hubo nada).
  final List<CategoryTotal>? previous;

  /// Con qué se compara: «al 28 de noviembre».
  final String comparedWith;

  /// Categorías del espacio: cada porción toma el color de la suya, el mismo que
  /// ve en las listas. Sin ellas (o si dos chocan) se usa la paleta de la gráfica.
  final List<Category> categories;
  final bool hidden;

  /// Solo dona y leyenda, sin la lista completa (para Inicio).
  final bool compact;

  /// En la lista completa, cuántas categorías se muestran como mucho (las
  /// mayores); sin él, todas. Quien la muestra decide cuándo verlas todas, con
  /// [onToggle].
  final int? limit;
  final VoidCallback? onToggle;
  final ValueChanged<CategoryTotal>? onSelect;

  /// Al tocar una fila de la lista: abre el detalle de esa categoría, con el color
  /// con que se dibuja aquí. Sin él, la fila hace lo que diga [onSelect].
  final void Function(CategoryTotal row, Color color)? onDetail;
  @override
  State<CategoryBreakdown> createState() => _CategoryBreakdownState();
}

class _CategoryBreakdownState extends State<CategoryBreakdown> {
  int? _selected;

  /// La lista ya se dibujó una vez. Solo esa primera vez los renglones llegan
  /// uno tras otro; los que nacen después (otro periodo, «Ver todo») aparecen
  /// sin más, para que la lista no parpadee.
  bool _listed = false;

  @override
  void didUpdateWidget(covariant CategoryBreakdown old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind ||
        old.currency != widget.currency ||
        old.rows.length != widget.rows.length) {
      _selected = null;
    }
  }

  String _money(BigInt value) =>
      widget.hidden ? '••••' : formatAmount(value, widget.currency);

  BigInt get _total =>
      widget.rows.fold(BigInt.zero, (sum, row) => sum + row.amount);

  /// Cinco mayores y, si hay más, «Otras» como una sola porción.
  List<({String label, BigInt amount, int? rank, CategoryTotal? row})>
  get _entries {
    final top = widget.rows.take(ChartColors.slots).toList();
    final rest = widget.rows.skip(ChartColors.slots);
    final restTotal = rest.fold(BigInt.zero, (sum, row) => sum + row.amount);
    return [
      for (var i = 0; i < top.length; i++)
        (label: top[i].name, amount: top[i].amount, rank: i, row: top[i]),
      if (restTotal > BigInt.zero)
        (label: 'Otras', amount: restTotal, rank: null, row: null),
    ];
  }

  /// Un color por cada una de las mayores. Es el de su categoría —el mismo que
  /// tiene en Inicio y Movimientos— salvo que no se encuentre o se parezca a otro
  /// ya usado: entonces entra el de la paleta de la gráfica, validada para que
  /// las porciones se distingan entre sí.
  List<Color> _sliceColors(Brightness brightness) {
    final colors = <Color>[];
    final top = widget.rows.take(ChartColors.slots).toList();
    for (var i = 0; i < top.length; i++) {
      final category = widget.categories
          .where((c) => c.id == top[i].id)
          .firstOrNull;
      Color? own;
      if (category != null) {
        final presented = presentedCategory(
          category: category,
          name: top[i].name,
          kind: widget.kind,
          id: top[i].id,
        );
        own = TintedDot.accent(categoryColor(presented.color), brightness);
      }
      colors.add(
        own == null || colors.any((used) => _alike(used, own!))
            ? ChartColors.slice(i, brightness)
            : own,
      );
    }
    return colors;
  }

  /// Dos colores que a simple vista son el mismo (distancia en RGB pequeña).
  static bool _alike(Color a, Color b) {
    final r = (a.r - b.r) * 255, g = (a.g - b.g) * 255, bl = (a.b - b.b) * 255;
    return r * r + g * g + bl * bl < 56 * 56;
  }

  /// El color de una categoría en la lista: el de su ficha. Cada renglón ya se
  /// distingue por su nombre y su icono, así que no hace falta cambiarlo aunque
  /// dos se parezcan.
  Color _rowColor(CategoryTotal row, int rank, Brightness brightness) {
    final category = widget.categories.where((c) => c.id == row.id).firstOrNull;
    return category == null
        ? ChartColors.slice(rank, brightness)
        : TintedDot.accent(categoryColor(_present(row).color), brightness);
  }

  Category _present(CategoryTotal row) => presentedCategory(
    category: widget.categories.where((c) => c.id == row.id).firstOrNull,
    name: row.name,
    kind: widget.kind,
    id: row.id,
  );

  /// «L 860.00 menos», «igual» o «nuevo» frente al periodo anterior.
  ({String text, String hint, bool strong})? _change(CategoryTotal row) {
    final previous = widget.previous;
    if (previous == null) return null;
    final before = previous
        .where((other) => other.id == row.id)
        .fold(BigInt.zero, (sum, other) => sum + other.amount);
    final than = widget.comparedWith;
    if (before == BigInt.zero) {
      return (text: 'nuevo', hint: 'nada $than', strong: false);
    }
    final diff = row.amount - before;
    if (diff == BigInt.zero) {
      return (text: 'igual', hint: 'igual que $than', strong: false);
    }
    final more = diff > BigInt.zero;
    final text = '${_money(diff.abs())} ${more ? 'más' : 'menos'}';
    return (
      text: text,
      hint: '$text que $than',
      // Lo que conviene ver: un gasto que subió o un ingreso que bajó.
      strong: more == (widget.kind == 'expense'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final entries = _entries;
    final total = _total;
    if (total <= BigInt.zero) return const SizedBox.shrink();
    final sliceColors = _sliceColors(brightness);
    Color colorOf(int? rank) => rank == null || rank >= sliceColors.length
        ? ChartColors.other(brightness)
        : sliceColors[rank];
    final selected = _selected != null && _selected! < entries.length
        ? entries[_selected!]
        : null;
    final summary = entries
        .map((entry) => '${entry.label} ${formatPercent(entry.amount, total)}')
        .join(', ');
    final noun = widget.kind == 'income' ? 'ingresos' : 'gastos';
    // Con fuente grande la leyenda necesita todo el ancho: va debajo de la dona.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final donut = Donut(
      slices: [
        for (final entry in entries)
          DonutSlice(
            label: entry.label,
            amount: entry.amount,
            color: colorOf(entry.rank),
          ),
      ],
      selected: _selected,
      size: widget.compact ? 148 : 176,
      // Tocar de nuevo la porción elegida la suelta.
      onSelected: (index) =>
          setState(() => _selected = _selected == index ? null : index),
      centerTitle: _money(selected?.amount ?? total),
      centerCaption: selected?.label ?? 'total',
      semanticLabel: 'Reparto de $noun por categoría: $summary',
    );
    final legend = Column(
      children: [
        for (var i = 0; i < entries.length; i++)
          _LegendRow(
            label: entries[i].label,
            percent: formatPercent(entries[i].amount, total),
            color: colorOf(entries[i].rank),
            highlighted: _selected == i,
            onTap: widget.compact && entries[i].row != null
                ? () => widget.onSelect?.call(entries[i].row!)
                : () => setState(() => _selected = _selected == i ? null : i),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // La lista de abajo ya da nombre, importe y porcentaje: la leyenda solo
        // se queda donde no hay lista (la versión compacta).
        if (widget.compact && large) ...[
          Center(child: donut),
          const SizedBox(height: 8),
          legend,
        ] else if (widget.compact)
          Row(
            children: [
              donut,
              const SizedBox(width: 16),
              Expanded(child: legend),
            ],
          ),
        if (!widget.compact) ..._list(theme),
      ],
    );
  }

  List<Widget> _list(ThemeData theme) {
    final rows = widget.rows;
    final shares = wholePercents([for (final row in rows) row.amount]);
    final shown = rows.take(widget.limit ?? rows.length).length;
    final rest = rows.skip(shown);
    final restTotal = rest.fold(BigInt.zero, (sum, row) => sum + row.amount);
    final entering = !_listed;
    _listed = true;
    return [
      for (final (index, row) in rows.take(shown).indexed)
        () {
          final color = _rowColor(row, index, theme.brightness);
          final change = _change(row);
          return StaggeredEntry(
            key: ValueKey('${widget.kind}-${row.id ?? row.name}'),
            index: index,
            enabled: entering,
            child: RankedRow(
              leading: CategoryDot(category: _present(row), size: 40),
              name: row.name,
              amount: _money(row.amount),
              share: formatShare(shares[index], row.amount),
              ratio: chartRatio('${row.amount}', _total),
              color: color,
              change: change?.text,
              changeHint: change?.hint,
              strongChange: change?.strong ?? false,
              onTap: row.id == null
                  ? null
                  : widget.onDetail != null
                  ? () => widget.onDetail!(row, color)
                  : widget.onSelect != null
                  ? () => widget.onSelect!(row)
                  : null,
            ),
          );
        }(),
      if (widget.onToggle != null && (rest.isNotEmpty || widget.limit == null))
        StaggeredEntry(
          key: const ValueKey('breakdown-more'),
          index: shown,
          enabled: entering,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  rest.isEmpty
                      ? ''
                      : '${rest.length == 1 ? 'Otra' : 'Otras ${rest.length}'} · ${_money(restTotal)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: widget.onToggle,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.only(left: 16),
                ),
                child: Text(rest.isEmpty ? 'Ver menos' : 'Ver todo'),
              ),
            ],
          ),
        ),
    ];
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.label,
    required this.percent,
    required this.color,
    required this.highlighted,
    required this.onTap,
  });
  final String label, percent;
  final Color color;
  final bool highlighted;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Sinks(
      scale: .97,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PistoTokens.radiusSm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: highlighted ? FontWeight.w700 : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                percent,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
