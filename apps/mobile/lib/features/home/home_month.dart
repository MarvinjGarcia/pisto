import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/theme/semantic_colors.dart';
import '../statistics/statistics_repository.dart';
import '../../core/widgets/pressable.dart';

/// Bajo el saldo: cuánto te queda del mes (lo que entró menos lo que salió) o,
/// si gastaste más, por cuánto te pasaste. Las dos frases miden parecido y caben
/// en un renglón. Tocarla abre Estadísticas. Con los saldos ocultos no se
/// muestra, y sin movimientos en el mes tampoco.
class HomeMonthLeft extends StatelessWidget {
  const HomeMonthLeft({
    super.key,
    required this.statistics,
    required this.currency,
    required this.now,
    this.onTap,
  });
  final Statistics statistics;
  final String currency;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final totals = statistics.totalsFor(currency);
    if (totals == null ||
        (totals.income == BigInt.zero && totals.expense == BigInt.zero)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final colors = PistoColors.of(context);
    final left = totals.income - totals.expense;
    final over = left.isNegative;
    final month = formatMonthYear(DateTime(now.year, now.month), now: now);
    final amount = formatAmount(left.abs(), currency);
    final text = over
        ? 'Te pasaste $amount en $month'
        : 'Te quedan $amount de $month';
    final color = over ? colors.negative : colors.income;
    return Align(
      alignment: Alignment.centerLeft,
      child: Sinks(
        child: Material(
          // Opaca: la escena de la temporada pasa por detrás.
          color: Color.alphaBlend(
            color.withValues(alpha: .12),
            theme.scaffoldBackgroundColor,
          ),
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    over ? LucideIcons.chevronDown : LucideIcons.chevronUp,
                    size: 14,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      text,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
