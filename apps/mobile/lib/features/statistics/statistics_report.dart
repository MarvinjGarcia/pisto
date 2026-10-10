import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../workspaces/finance_repository.dart';
import 'statistics_repository.dart';

class StatisticsReport extends StatelessWidget {
  const StatisticsReport({super.key, required this.report});
  final Statistics report;
  Widget _bar(
    BuildContext context,
    String label,
    String amount,
    String currency,
    BigInt maximum,
    bool income,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${formatMoney(BigInt.parse(amount), currency)}'),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: chartRatio(amount, maximum),
          minHeight: 10,
          color: income
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.tertiary,
          semanticsLabel: label,
          semanticsValue:
              '${(chartRatio(amount, maximum) * 100).toStringAsFixed(1)} %',
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Período: ${formatApiDay(report.from)} — ${formatApiDay(report.to)} (ambos incluidos).',
      ),
      if (report.totals.isEmpty)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('No hay ingresos o gastos en este período.'),
        ),
      for (final total in report.totals) _group(context, total),
    ],
  );
  Widget _group(BuildContext context, Map<String, dynamic> total) {
    final currency = total['currency'] as String;
    final months = report.monthly
        .where((row) => row['currency'] == currency)
        .toList();
    var maximum = BigInt.one;
    for (final row in months) {
      for (final field in ['income', 'expense']) {
        final amount = BigInt.parse(row[field] as String);
        if (amount > maximum) maximum = amount;
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(currency, style: Theme.of(context).textTheme.headlineSmall),
            for (final (label, field) in [
              ('Ingresos', 'income'),
              ('Gastos', 'expense'),
              ('Neto del período', 'net'),
            ])
              Text(
                '$label: ${formatMoney(BigInt.parse(total[field] as String), currency)}',
              ),
            Text('Movimientos: ${total['count']}'),
            const SizedBox(height: 16),
            Text(
              'Evolución mensual',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final row in months) ...[
              const SizedBox(height: 12),
              Text(formatMonth(row['month'] as String)),
              _bar(
                context,
                'Ingreso',
                row['income'] as String,
                currency,
                maximum,
                true,
              ),
              _bar(
                context,
                'Gasto',
                row['expense'] as String,
                currency,
                maximum,
                false,
              ),
              Text(
                'Neto: ${formatMoney(BigInt.parse(row['net'] as String), currency)}',
              ),
            ],
            for (final kind in ['expense', 'income'])
              _breakdown(
                context,
                currency,
                kind,
                BigInt.parse(total[kind] as String),
              ),
          ],
        ),
      ),
    );
  }

  Widget _breakdown(
    BuildContext context,
    String currency,
    String kind,
    BigInt total,
  ) {
    final categories =
        report.categories
            .where((row) => row['currency'] == currency && row['kind'] == kind)
            .toList()
          ..sort((a, b) {
            final order = BigInt.parse(b['amount'] as String)
                .compareTo(BigInt.parse(a['amount'] as String));
            return order != 0
                ? order
                : (a['name'] as String).compareTo(b['name'] as String);
          });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          '${kind == 'expense' ? 'Gastos' : 'Ingresos'} por categoría',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (categories.isEmpty) const Text('Sin movimientos.'),
        for (final category in categories) ...[
          _bar(
            context,
            '${category['name']} · ${category['count']} movimientos',
            category['amount'] as String,
            currency,
            total,
            kind == 'income',
          ),
          Text(
            '${(chartRatio(category['amount'] as String, total) * 100).toStringAsFixed(1)} %',
          ),
        ],
      ],
    );
  }
}
