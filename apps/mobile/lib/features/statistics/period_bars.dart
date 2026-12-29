import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/money_format.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/theme/semantic_colors.dart';
import 'statistics_period.dart';
import 'statistics_repository.dart';

ValueKey<String> periodBarKey(DateTime start) =>
    ValueKey<String>('stats-bar-${apiDate(start)}');

/// Las barras de los últimos periodos, que además llevan a cada uno: la que se
/// mira va en tinta, las demás en beige. Las flechas pasan al anterior o al
/// siguiente. Mientras no llegan los importes se ven las etiquetas con un asomo
/// de barra, y ya se pueden tocar.
///
/// Cuando llegan los importes, las barras suben una tras otra desde ese asomo.
/// Después, al cambiar de selección o de cifras, se mueven todas a la vez.
class PeriodBars extends StatefulWidget {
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

  /// Lo que espera cada barra a la anterior para empezar a subir.
  static const riseStep = Duration(milliseconds: 70);

  @override
  State<PeriodBars> createState() => _PeriodBarsState();
}

class _PeriodBarsState extends State<PeriodBars>
    with SingleTickerProviderStateMixin {
  /// Alto de la barra más alta.
  static const _tallest = 62.0;

  /// Lo más atrás que se llega con la flecha.
  static final _oldest = DateTime(2000);

  /// El reloj de la entrada: mientras corre, cada barra recibe su altura cuando
  /// le toca y sube con su propia animación. Parado (lo normal), no hace nada.
  late final AnimationController _rise = AnimationController(
    vsync: this,
    value: 1,
  );
  bool _started = false;

  /// Lo que dura la entrada entera: el turno de la última más su subida.
  Duration get _riseTime =>
      PeriodBars.riseStep * (widget.starts.length - 1).clamp(0, 12) +
      PistoMotion.standard;

  /// Empieza la entrada. Con «reducir animaciones» las barras ya están arriba.
  void _enter() {
    if (reduceMotion(context)) {
      _rise.value = 1;
      return;
    }
    // Si nacen tapadas (bajo la carta del cambio de espacio), esperan abajo y
    // suben al destaparse.
    _held = true;
    _rise.duration = _riseTime;
    EntryCurtain.whenLifted(() {
      if (!mounted) return;
      _held = false;
      _rise.forward(from: 0);
    });
  }

  /// La entrada espera a que se destape la pantalla.
  bool _held = false;

  /// ¿Ya le tocó a la barra [index]? Sin entrada en marcha, a todas.
  bool _risen(int index) {
    if (_held) return false;
    if (!_rise.isAnimating) return true;
    final elapsed = _rise.value * _riseTime.inMilliseconds;
    return elapsed > PeriodBars.riseStep.inMilliseconds * index;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (widget.amounts != null) _enter();
    } else if (reduceMotion(context)) {
      _held = false;
      _rise.value = 1;
    }
  }

  @override
  void didUpdateWidget(PeriodBars old) {
    super.didUpdateWidget(old);
    // Llegaron los importes de unas barras que estaban en su asomo.
    if (old.amounts == null && widget.amounts != null) _enter();
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _rise,
    builder: (context, _) => _bars(context),
  );

  Widget _bars(BuildContext context) {
    final PeriodBars(
      :span,
      :starts,
      :selected,
      :current,
      :currency,
      :now,
      :onSelected,
      :hidden,
    ) = widget;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final amounts = widget.amounts;
    final entering = _rise.isAnimating;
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
                            entering
                                ? PistoMotion.standard
                                : const Duration(milliseconds: 520),
                          ),
                          curve: Curves.easeOutCubic,
                          width: double.infinity,
                          // Un periodo sin nada deja un asomo de barra: está,
                          // solo que en cero. Y la que aún espera su turno.
                          height: amounts == null || !_risen(index)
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
