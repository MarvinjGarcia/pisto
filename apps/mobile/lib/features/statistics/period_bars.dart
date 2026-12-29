import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/money_format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';

ValueKey<String> periodBarKey(DateTime start) =>
    ValueKey<String>('stats-bar-${apiDate(start)}');

/// Las barras de los últimos periodos, que además llevan a cada uno: la que se
/// mira va en tinta, las demás en beige. Las flechas pasan al anterior o al
/// siguiente. Mientras no llegan los importes se ven las etiquetas con un asomo
/// de barra, y ya se pueden tocar.
class PeriodBars extends StatelessWidget {
  const PeriodBars({
    super.key,
    required this.span,
    required this.starts,
    required this.amounts,
    required this.selected,
    required this.current,
    required this.currency,
    required this.now,
    required this.onSelected,
    this.hidden = false,
  });
  final StatsSpan span;

  /// Primer día de cada periodo, del más antiguo al más reciente.
  final List<DateTime> starts;

  /// Lo de cada periodo; null mientras carga (o si falló).
  final List<BigInt>? amounts;

  /// El periodo que se mira y el que está en curso (el último al que se llega).
  final DateTime selected, current;
  final String currency;
  final DateTime now;
  final ValueChanged<DateTime> onSelected;
  final bool hidden;

  /// Alto de la barra más alta.
  static const _tallest = 62.0;

  /// Lo más atrás que se llega con la flecha.
  static final _oldest = DateTime(2000);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final amounts = this.amounts;
    final top = (amounts ?? const <BigInt>[]).fold(
      BigInt.zero,
      (max, amount) => amount > max ? amount : max,
    );
    final noun = switch (span) {
      StatsSpan.week => ('Semana anterior', 'Semana siguiente'),
      StatsSpan.year => ('Año anterior', 'Año siguiente'),
      _ => ('Mes anterior', 'Mes siguiente'),
    };
    final before = stepPeriod(span, selected, -1);
    final after = stepPeriod(span, selected, 1);

    Widget arrow(IconData icon, String tooltip, DateTime? target) => IconButton(
      onPressed: target == null ? null : () => onSelected(target),
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      color: scheme.onSurfaceVariant,
      disabledColor: colors.line,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        minimumSize: const Size(32, 48),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );

    return Row(
      children: [
        arrow(
          LucideIcons.chevronLeft,
          noun.$1,
          before.isBefore(_oldest) ? null : before,
        ),
        const SizedBox(width: 4),
        for (final (index, start) in starts.indexed) ...[
          if (index > 0) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              key: periodBarKey(start),
              button: true,
              selected: start == selected,
              label:
                  '${barCaption(span, start, now)}'
                  '${amounts == null ? '' : ': ${hidden ? 'oculto' : formatAmount(amounts[index], currency)}'}',
              excludeSemantics: true,
              onTap: () => onSelected(start),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(start),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 4),
                    SizedBox(
                      height: _tallest,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: AnimatedContainer(
                          duration: motionDuration(
                            context,
                            const Duration(milliseconds: 380),
                          ),
                          curve: Curves.easeOutCubic,
                          width: double.infinity,
                          // Un periodo sin nada deja un asomo de barra: está,
                          // solo que en cero.
                          height: amounts == null
                              ? 6
                              : (_tallest *
                                        chartRatio('${amounts[index]}', top))
                                    .clamp(6.0, _tallest),
                          decoration: BoxDecoration(
                            color: start == selected
                                ? scheme.onSurface
                                : colors.line,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        barLabel(span, start),
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          fontWeight: start == selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: start == selected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(width: 4),
        arrow(
          LucideIcons.chevronRight,
          noun.$2,
          after.isAfter(current) ? null : after,
        ),
      ],
    );
  }
}
