import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/charts/daily_bars.dart';
import '../../core/format.dart';
import '../../core/motion/content_transition.dart';
import '../../core/money_format.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../statistics/statistics_repository.dart';
import 'home_category.dart';

/// One analysis at a time, preserving the two distinct reporting periods.
class HomeSpending extends StatefulWidget {
  const HomeSpending({
    super.key,
    required this.rows,
    required this.categories,
    required this.daily,
    required this.currency,
    required this.hidden,
    this.compact = false,
    this.dailyAvailable = true,
    this.categoriesAvailable = true,
    this.onRetry,
    this.onSelect,
  });
  final List<CategoryTotal> rows;
  final List<Category> categories;
  final List<SeriesPoint> daily;
  final String currency;
  final bool hidden;
  final bool compact;
  final bool dailyAvailable, categoriesAvailable;
  final VoidCallback? onRetry;
  final ValueChanged<CategoryTotal>? onSelect;

  @override
  State<HomeSpending> createState() => _HomeSpendingState();
}

class _HomeSpendingState extends State<HomeSpending> {
  bool? _daily;
  bool _all = false;

  @override
  void didUpdateWidget(covariant HomeSpending oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currency != widget.currency) _all = false;
  }

  String _money(BigInt amount) =>
      widget.hidden ? '••••' : formatAmount(amount, widget.currency);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final daily = _daily ?? widget.rows.isEmpty;
    final total = widget.daily.fold(
      BigInt.zero,
      (sum, point) => sum + point.expense,
    );
    if (widget.compact) {
      return _compact(context, total);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final (label, value) in [
              ('Por categoría', false),
              ('Por día', true),
            ])
              Expanded(
                child: Semantics(
                  selected: daily == value,
                  button: true,
                  child: InkWell(
                    onTap: () => setState(() => _daily = value),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 8,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: daily == value
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.outlineVariant,
                            width: daily == value ? 2 : 1,
                          ),
                        ),
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: daily == value
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        ContentResize(
          child: ContentTransition(
            changeKey: daily,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                Text(
                  daily ? 'Últimos 30 días' : 'Este mes',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if ((daily && !widget.dailyAvailable) ||
                    (!daily && !widget.categoriesAvailable))
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        daily
                            ? 'No pudimos cargar el gasto diario.'
                            : 'No pudimos cargar los gastos por categoría.',
                      ),
                      if (widget.onRetry != null)
                        TextButton(
                          onPressed: widget.onRetry,
                          child: const Text('Reintentar'),
                        ),
                    ],
                  )
                else if (daily)
                  if (widget.daily.isEmpty || total == BigInt.zero)
                    const Text('No hay gastos en los últimos 30 días.')
                  else
                    DailyBars(
                      values: [for (final point in widget.daily) point.expense],
                      height: 88,
                      caption: '${_money(total)} en gastos',
                      captionAt: (i) =>
                          '${formatWeekday(widget.daily[i].period)} · ${_money(widget.daily[i].expense)}',
                      semanticLabel:
                          'Gasto diario de los últimos 30 días, ${_money(total)} en total',
                    )
                else ...[
                  if (widget.rows.isEmpty)
                    const Text('No hay gastos por categoría este mes.'),
                  for (final row in (_all ? widget.rows : widget.rows.take(5)))
                    _category(row),
                  if (widget.rows.length > 5)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(() => _all = !_all),
                        child: Text(
                          _all
                              ? 'Ver menos'
                              : widget.rows.length == 6
                              ? 'Ver 1 categoría más'
                              : 'Ver ${widget.rows.length - 5} categorías más',
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _compact(BuildContext context, BigInt dailyTotal) {
    final theme = Theme.of(context);
    final monthlyTotal = widget.rows.fold(
      BigInt.zero,
      (sum, row) => sum + row.amount,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.categoriesAvailable &&
              (!widget.dailyAvailable || dailyTotal <= BigInt.zero))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('No pudimos cargar el gasto por categoría.'),
                  ),
                  if (widget.onRetry != null)
                    TextButton(
                      onPressed: widget.onRetry,
                      child: const Text('Reintentar'),
                    ),
                ],
              ),
            )
          else if (widget.rows.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Principales categorías',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  _money(monthlyTotal),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final row in widget.rows.take(3)) _category(row),
          ] else if (widget.dailyAvailable && dailyTotal > BigInt.zero) ...[
            Text(
              'Últimos 30 días',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DailyBars(
                values: [for (final point in widget.daily) point.expense],
                height: 72,
                caption: '${_money(dailyTotal)} en gastos',
                captionAt: (i) =>
                    '${formatWeekday(widget.daily[i].period)} · ${_money(widget.daily[i].expense)}',
                semanticLabel:
                    'Gasto diario de los últimos 30 días, ${_money(dailyTotal)} en total',
              ),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('No hay gastos registrados en este período.'),
            ),
        ],
      ),
    );
  }

  Widget _category(CategoryTotal row) {
    final theme = Theme.of(context);
    final total = widget.rows.fold(
      BigInt.zero,
      (sum, item) => sum + item.amount,
    );
    final ratio = total <= BigInt.zero
        ? 0.0
        : ((row.amount * BigInt.from(10000)) ~/ total).toDouble() / 10000;
    final category =
        widget.categories.where((c) => c.id == row.id).firstOrNull ??
        Category(
          id: row.id ?? '',
          name: row.name,
          kind: 'expense',
          color: null,
          icon: null,
          archived: false,
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onSelect == null || row.id == null
            ? null
            : () => widget.onSelect!(row),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              CategoryDot(
                category: homeCategory(
                  category: category,
                  name: row.name,
                  kind: 'expense',
                  id: row.id,
                ),
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(row.name, style: theme.textTheme.bodyMedium),
                        Text(
                          _money(row.amount),
                          style: theme.textTheme.titleSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio.clamp(0, 1),
                              minHeight: 4,
                              color: theme.colorScheme.onSurfaceVariant,
                              backgroundColor: theme.colorScheme.outlineVariant,
                              semanticsLabel: row.name,
                              semanticsValue: formatPercent(row.amount, total),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          formatPercent(row.amount, total),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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
    );
  }
}
