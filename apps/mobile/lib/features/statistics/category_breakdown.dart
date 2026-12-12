import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/charts/chart_colors.dart';
import '../../core/charts/chart_format.dart';
import '../../core/charts/donut.dart';
import '../../core/money_format.dart';
import '../../core/widgets/tinted_dot.dart';
import '../../core/motion/motion.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../categories/category_presentation.dart';
import 'statistics_repository.dart';
import '../../core/theme/tokens.g.dart';

/// Reparto por categoría.
///
/// - Completo (Estadísticas): la lista de categorías de mayor a menor, cada una
///   con su ficha de color e icono, su importe y una barra que crece al aparecer.
///   No lleva dona: la lista ya da nombre, proporción e importe exacto, y es la
///   que lleva al detalle.
/// - Compacto: dona con las cinco mayores más «Otras» y su leyenda.
class CategoryBreakdown extends StatefulWidget {
  const CategoryBreakdown({
    super.key,
    required this.rows,
    required this.currency,
    required this.kind,
    this.previous = const [],
    this.categories = const [],
    this.hidden = false,
    this.compact = false,
    this.onSelect,
    this.onDetail,
  });

  /// Categorías de una moneda y tipo, de mayor a menor importe.
  final List<CategoryTotal> rows;
  final String currency, kind;

  /// Las mismas categorías en el periodo anterior (puede estar vacío).
  final List<CategoryTotal> previous;

  /// Categorías del espacio: cada porción toma el color de la suya, el mismo que
  /// ve en las listas. Sin ellas (o si dos chocan) se usa la paleta de la gráfica.
  final List<Category> categories;
  final bool hidden;

  /// Solo dona y leyenda, sin la lista completa (para Inicio).
  final bool compact;
  final ValueChanged<CategoryTotal>? onSelect;

  /// Al tocar una fila de la lista: abre el detalle de esa categoría, con el color
  /// con que se dibuja aquí. Sin él, la fila hace lo que diga [onSelect].
  final void Function(CategoryTotal row, Color color)? onDetail;
  @override
  State<CategoryBreakdown> createState() => _CategoryBreakdownState();
}

class _CategoryBreakdownState extends State<CategoryBreakdown> {
  int? _selected;
  bool _all = false;
  static const _collapsed = 8;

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

  BigInt _previousOf(CategoryTotal row) {
    for (final candidate in widget.previous) {
      if (candidate.id == row.id && candidate.name == row.name) {
        return candidate.amount;
      }
    }
    return BigInt.zero;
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
        if (!widget.compact) ...[
          for (final (index, row)
              in (_all ? widget.rows : widget.rows.take(_collapsed)).indexed)
            _RankedRow(
              row: row,
              category: presentedCategory(
                category: widget.categories
                    .where((c) => c.id == row.id)
                    .firstOrNull,
                name: row.name,
                kind: widget.kind,
                id: row.id,
              ),
              color: colorOf(index < ChartColors.slots ? index : null),
              percent: formatPercent(row.amount, total),
              ratio: chartRatio(
                row.amount.toString(),
                widget.rows.first.amount,
              ),
              amount: _money(row.amount),
              highlighted: _selected == index && index < ChartColors.slots,
              previous: _previousOf(row),
              kind: widget.kind,
              hidden: widget.hidden,
              onTap: row.id == null
                  ? null
                  : widget.onDetail != null
                  ? () => widget.onDetail!(
                      row,
                      colorOf(index < ChartColors.slots ? index : null),
                    )
                  : widget.onSelect != null
                  ? () => widget.onSelect!(row)
                  : null,
            ),
          if (widget.rows.length > _collapsed)
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              child: Text(
                _all
                    ? 'Ver menos'
                    : 'Ver las ${widget.rows.length - _collapsed} restantes',
              ),
            ),
        ],
      ],
    );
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
    return InkWell(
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
    );
  }
}

class _RankedRow extends StatelessWidget {
  const _RankedRow({
    required this.row,
    required this.category,
    required this.color,
    required this.percent,
    required this.ratio,
    required this.amount,
    required this.previous,
    required this.kind,
    required this.hidden,
    required this.onTap,
    this.highlighted = false,
  });
  final CategoryTotal row;

  /// Cómo se dibuja la categoría (su ficha de color e icono).
  final Category category;
  final Color color;
  final String percent, amount;
  final double ratio;
  final BigInt previous;
  final String kind;
  final bool hidden;
  final VoidCallback? onTap;

  /// La porción de la dona que está elegida.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final change = variationPercent(row.amount, previous);
    final changeText = change == null
        ? null
        : '${change > 0
              ? '↑'
              : change < 0
              ? '↓'
              : '='} ${formatVariation(change)}';
    // Dos líneas por categoría: nombre e importe, y la barra con su reparto y su
    // variación al final. Cuántos movimientos son ya se ve al abrir la categoría.
    final detail = [percent, ?changeText].join(' · ');
    // Crece desde cero al aparecer, una sola vez.
    final bar = ExcludeSemantics(
      child: SizedBox(
        height: 6,
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: reduceMotion(context) ? ratio : 0,
                end: ratio,
              ),
              duration: motionDuration(
                context,
                const Duration(milliseconds: 700),
              ),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: highlighted ? 6 : 5,
                color: color,
                backgroundColor: theme.colorScheme.outlineVariant.withValues(
                  alpha: .5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PistoTokens.radiusSm),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CategoryDot(category: category, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              row.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: highlighted
                                    ? FontWeight.w700
                                    : null,
                              ),
                            ),
                          ),
                          Text(
                            amount,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (onTap != null)
                            Icon(
                              LucideIcons.chevronRight,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Decorativa: el porcentaje ya está en el texto. Sin excluirla,
                      // fusionaría su rol de barra de progreso con el de botón de la
                      // fila. La elegida en la dona engrosa su barra, sin mover la
                      // lista.
                      if (MediaQuery.textScalerOf(context).scale(1) > 1.3) ...[
                        // Con letra grande el texto no cabe junto a la barra: baja.
                        bar,
                        const SizedBox(height: 6),
                        Text(detail, style: muted),
                      ] else
                        Row(
                          children: [
                            Expanded(child: bar),
                            const SizedBox(width: 12),
                            // Ancho mínimo fijo y alineado a la derecha: si el texto
                            // cambiara de ancho de una fila a otra, cada barra
                            // terminaría en un sitio distinto y dejarían de poder
                            // compararse a simple vista.
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 100),
                              child: Text(
                                detail,
                                textAlign: TextAlign.end,
                                style: muted,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
