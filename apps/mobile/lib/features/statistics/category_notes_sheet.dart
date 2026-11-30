import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/charts/chart_format.dart';
import '../../core/money_format.dart';
import '../../core/widgets/error_panel.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import 'statistics_repository.dart';
import '../../core/widgets/pisto_loader.dart';

/// Abre el detalle de una categoría: en qué se fue, nota por nota («Netflix»,
/// «Spotify»…). [filters] son los de `categoryNotes`; [onOpenMovements] lleva al
/// listado de movimientos de esa categoría y periodo (sin él no hay botón).
Future<void> showCategoryNotes(
  BuildContext context, {
  required StatisticsRepository repository,
  required String workspace,
  required CategoryTotal row,
  required Category category,
  required Color color,
  required Map<String, String> filters,
  required String period,
  required bool hidden,
  VoidCallback? onOpenMovements,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => CategoryNotesSheet(
    repository: repository,
    workspace: workspace,
    row: row,
    category: category,
    color: color,
    filters: filters,
    period: period,
    hidden: hidden,
    onOpenMovements: onOpenMovements,
  ),
);

/// Hoja con el reparto de una categoría por nota. Pide los datos al abrirse; si
/// falla, ofrece reintentar y deja igualmente ir a los movimientos.
class CategoryNotesSheet extends StatefulWidget {
  const CategoryNotesSheet({
    super.key,
    required this.repository,
    required this.workspace,
    required this.row,
    required this.category,
    required this.color,
    required this.filters,
    required this.period,
    required this.hidden,
    this.onOpenMovements,
  });
  final StatisticsRepository repository;
  final String workspace;
  final CategoryTotal row;

  /// Cómo se dibuja la categoría (icono y color), para el círculo del título.
  final Category category;

  /// El color de la categoría en el reparto de la pantalla, para las barras.
  final Color color;
  final Map<String, String> filters;

  /// El rango en texto («12 ago – 10 sept»).
  final String period;
  final bool hidden;
  final VoidCallback? onOpenMovements;

  @override
  State<CategoryNotesSheet> createState() => _CategoryNotesSheetState();
}

class _CategoryNotesSheetState extends State<CategoryNotesSheet> {
  CategoryNotes? _notes;
  String? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final notes = await widget.repository.categoryNotes(
        widget.workspace,
        widget.filters,
      );
      if (!mounted || generation != _generation) return;
      setState(() => _notes = notes);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(
        () => _error = error is ApiException
            ? error.message
            : 'No pudimos cargar el detalle.',
      );
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  String _money(BigInt value) =>
      widget.hidden ? '••••' : formatAmount(value, widget.row.currency);

  String _times(int count) => count == 1 ? '1 vez' : '$count veces';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final row = widget.row;
    final movements = row.count == 1 ? '1 movimiento' : '${row.count} movimientos';
    final notes = _notes;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryDot(category: widget.category, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          row.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        '${_money(row.amount)} · ${widget.period} · $movements',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading && notes == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: PistoLoader()),
              )
            else if (_error != null && notes == null)
              ErrorPanel(message: _error!, retry: _load)
            else if (notes != null)
              ..._body(theme, notes),
            if (widget.onOpenMovements != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onOpenMovements!();
                },
                child: Text(
                  row.count == 1
                      ? 'Ver el movimiento'
                      : 'Ver los ${row.count} movimientos',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _body(ThemeData theme, CategoryNotes notes) {
    if (!notes.hasDetail) {
      return [
        Text(
          'Todavía no hay detalles en las notas de esta categoría. Anota uno corto al registrar un movimiento (por ejemplo «Netflix») y aquí verás cuánto va a cada uno.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ];
    }
    // Con nombre primero; lo que junta varias, al final y más discreto.
    final rows = <({String label, NoteTotal total, bool quiet})>[
      for (final item in notes.items)
        (label: item.note ?? '', total: item, quiet: false),
      if (notes.rest.count > 0)
        (label: 'Otros', total: notes.rest, quiet: true),
      if (notes.unnamed.count > 0)
        (label: 'Sin detalle', total: notes.unnamed, quiet: true),
    ];
    final whole = notes.total.amount;
    final largest = rows.fold(
      BigInt.zero,
      (max, row) => row.total.amount > max ? row.total.amount : max,
    );
    return [
      const Divider(height: 1),
      for (final row in rows) ...[
        _NoteRow(
          label: row.label,
          amount: _money(row.total.amount),
          percent: formatPercent(row.total.amount, whole),
          times: _times(row.total.count),
          ratio: chartRatio(row.total.amount.toString(), largest),
          color: widget.color,
          quiet: row.quiet,
        ),
        const Divider(height: 1),
      ],
    ];
  }
}

/// Una nota: su nombre e importe, y debajo una barra con su parte del total.
class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.label,
    required this.amount,
    required this.percent,
    required this.times,
    required this.ratio,
    required this.color,
    required this.quiet,
  });
  final String label, amount, percent, times;
  final double ratio;
  final Color color;

  /// Un renglón que junta varias notas («Otros», «Sin detalle»): más discreto.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final detail = '$percent · $times';
    final bar = ExcludeSemantics(
      child: SizedBox(
        height: 6,
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 4,
              color: quiet ? theme.colorScheme.outline : color,
              backgroundColor: theme.colorScheme.outlineVariant.withValues(
                alpha: .5,
              ),
            ),
          ),
        ),
      ),
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: quiet ? theme.colorScheme.onSurfaceVariant : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  amount,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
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
                  // Ancho mínimo fijo y alineado a la derecha: así todas las
                  // barras terminan en el mismo sitio y se pueden comparar.
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 110),
                    child: Text(detail, textAlign: TextAlign.end, style: muted),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
