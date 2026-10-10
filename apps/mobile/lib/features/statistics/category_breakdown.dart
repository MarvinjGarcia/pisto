import 'package:flutter/material.dart';

import '../../core/charts/chart_colors.dart';
import '../../core/charts/chart_format.dart';
import '../../core/charts/donut.dart';
import '../../core/money_format.dart';
import 'statistics_repository.dart';

/// Reparto por categoría: dona con las cinco mayores más «Otras» y, debajo, la
/// lista completa con importes exactos (la dona solo da la proporción; la lista
/// es la vista accesible equivalente y lleva al listado de movimientos).
class CategoryBreakdown extends StatefulWidget {
  const CategoryBreakdown({
    super.key,
    required this.rows,
    required this.currency,
    required this.kind,
    this.previous = const [],
    this.hidden = false,
    this.compact = false,
    this.onSelect,
  });

  /// Categorías de una moneda y tipo, de mayor a menor importe.
  final List<CategoryTotal> rows;
  final String currency, kind;

  /// Las mismas categorías en el periodo anterior (puede estar vacío).
  final List<CategoryTotal> previous;
  final bool hidden;

  /// Solo dona y leyenda, sin la lista completa (para Inicio).
  final bool compact;
  final ValueChanged<CategoryTotal>? onSelect;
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
    Color colorOf(int? rank) => rank == null
        ? ChartColors.other(brightness)
        : ChartColors.slice(rank, brightness);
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
      onSelected: (index) => setState(() => _selected = index),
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
        if (large) ...[
          Center(child: donut),
          const SizedBox(height: 8),
          legend,
        ] else
          Row(
            children: [
              donut,
              const SizedBox(width: 16),
              Expanded(child: legend),
            ],
          ),
        if (!widget.compact) ...[
          const SizedBox(height: 12),
          for (final (index, row)
              in (_all ? widget.rows : widget.rows.take(_collapsed)).indexed)
            _RankedRow(
              row: row,
              color: colorOf(index < ChartColors.slots ? index : null),
              percent: formatPercent(row.amount, total),
              ratio: chartRatio(
                row.amount.toString(),
                widget.rows.first.amount,
              ),
              amount: _money(row.amount),
              previous: _previousOf(row),
              kind: widget.kind,
              hidden: widget.hidden,
              onTap: widget.onSelect != null && row.id != null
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
      borderRadius: BorderRadius.circular(8),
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
    required this.color,
    required this.percent,
    required this.ratio,
    required this.amount,
    required this.previous,
    required this.kind,
    required this.hidden,
    required this.onTap,
  });
  final CategoryTotal row;
  final Color color;
  final String percent, amount;
  final double ratio;
  final BigInt previous;
  final String kind;
  final bool hidden;
  final VoidCallback? onTap;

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
    final detail = [
      '${row.count} ${row.count == 1 ? 'movimiento' : 'movimientos'}',
      percent,
      ?changeText,
    ].join(' · ');
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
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
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      amount,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (onTap != null)
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                // Decorativa: el porcentaje ya está en el texto. Sin excluirla,
                // fusionaría su rol de barra de progreso con el de botón de la fila.
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 4,
                      color: color,
                      backgroundColor: theme.colorScheme.outlineVariant
                          .withValues(alpha: .5),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(detail, style: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
