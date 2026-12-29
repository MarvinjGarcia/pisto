import 'package:flutter/material.dart';

import '../workspaces/finance_repository.dart';
import 'statistics_period.dart';
import '../../core/motion/sheets.dart';

/// Los filtros de Estadísticas: fechas sin pestaña (30 o 90 días, otro rango), la
/// cuenta y la moneda. Un toque lo aplica y cierra: devuelve lo que hay que
/// hacer, o null si se cierra sin elegir.
Future<VoidCallback?> showStatisticsFilters(
  BuildContext context, {
  required StatsPeriod period,
  required String? periodName,
  required List<Account> accounts,
  required String? account,
  required List<String> currencies,
  required String currency,
  required ValueChanged<StatsPeriod> onPeriod,
  required VoidCallback onRange,
  required ValueChanged<String?> onAccount,
  required ValueChanged<String> onCurrency,
}) => showPistoSheet<VoidCallback>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) {
    final theme = Theme.of(context);
    void done(VoidCallback action) => Navigator.pop(context, action);
    Widget group(String title, List<Widget> chips) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: chips),
        ],
      ),
    );
    Widget chip(String label, bool selected, VoidCallback action) => ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => done(action),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Filtros', style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            group('Fechas', [
              for (final (span, label) in [
                (StatsSpan.days30, 'Últimos 30 días'),
                (StatsSpan.days90, 'Últimos 90 días'),
              ])
                chip(
                  label,
                  period.span == span,
                  () => onPeriod(StatsPeriod.current(span)),
                ),
              chip(
                period.span == StatsSpan.custom
                    ? periodName ?? 'Otro rango…'
                    : 'Otro rango…',
                period.span == StatsSpan.custom,
                onRange,
              ),
            ]),
            if (accounts.length > 1)
              group('Cuenta', [
                chip('Todas', account == null, () => onAccount(null)),
                for (final item in accounts)
                  chip(
                    '${item.name}${item.archived ? ' (archivada)' : ''}',
                    account == item.id,
                    () => onAccount(item.id),
                  ),
              ]),
            if (currencies.length > 1)
              group('Moneda', [
                for (final code in currencies)
                  chip(code, currency == code, () => onCurrency(code)),
              ]),
          ],
        ),
      ),
    );
  },
);
