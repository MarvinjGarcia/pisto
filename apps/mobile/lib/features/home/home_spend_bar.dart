import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/motion/motion.dart';
import '../../core/money_format.dart';
import '../../core/privacy.dart';
import '../../core/theme/tokens.g.dart';
import '../categories/category.dart';
import '../statistics/statistics_repository.dart';

class HomeExpenseGroup {
  const HomeExpenseGroup(this.key, this.label, this.amount, this.color);
  final String key, label;
  final BigInt amount;
  final Color color;
}

/// At most three groups: two leading categories and the exact remaining sum.
List<HomeExpenseGroup> homeExpenseGroups(
  List<CategoryTotal> rows,
  List<Category> categories,
  Brightness brightness,
) {
  final positive = rows.where((row) => row.amount > BigInt.zero).toList()
    ..sort((a, b) {
      final amount = b.amount.compareTo(a.amount);
      return amount == 0 ? a.name.compareTo(b.name) : amount;
    });
  final dark = brightness == Brightness.dark;
  // Sin color propio, la paleta de las gráficas (validada para distinguirse).
  final palette = dark ? PistoTokens.chartDark : PistoTokens.chartLight;
  final shown = positive.length > 3 ? positive.take(2) : positive;
  final result = <HomeExpenseGroup>[];
  for (final (i, row) in shown.indexed) {
    final saved = categories.where((c) => c.id == row.id).firstOrNull;
    final color = saved?.color;
    result.add(
      HomeExpenseGroup(
        '${row.id ?? 'uncategorized'}:${row.name}',
        row.name,
        row.amount,
        color != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)
            ? categoryColor(color)
            : palette[i],
      ),
    );
  }
  if (positive.length > 3) {
    result.add(
      HomeExpenseGroup(
        'grouped-other',
        'Otros',
        positive.skip(2).fold(BigInt.zero, (sum, row) => sum + row.amount),
        dark ? PistoTokens.chartOtherDark : PistoTokens.chartOtherLight,
      ),
    );
  }
  return result;
}

/// En qué se va el dinero del mes, en una sola barra: cada categoría es un
/// tramo de su color, en orden de mayor a menor, y debajo la lista con su
/// porcentaje e importe. Tocar un tramo o una fila la resalta (las demás se
/// atenúan); tocarla otra vez la suelta.
///
/// Sustituye a la dona de Inicio: Estadísticas ya tiene la suya, y una barra se
/// lee de un vistazo sin repetir el total que ya está arriba.
///
/// Al aparecer la barra crece de izquierda a derecha, una sola vez. Con los
/// importes ocultos no se dibujan proporciones (la barra queda neutra).
class HomeSpendBar extends StatefulWidget {
  const HomeSpendBar({
    super.key,
    required this.groups,
    required this.currency,
    required this.hidden,
  });
  final List<HomeExpenseGroup> groups;
  final String currency;
  final bool hidden;

  @override
  State<HomeSpendBar> createState() => _HomeSpendBarState();
}

class _HomeSpendBarState extends State<HomeSpendBar>
    with SingleTickerProviderStateMixin {
  static const _height = 14.0, _gap = 3.0;
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  String? _selected;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _entrance.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      _entrance.forward();
    }
  }

  @override
  void didUpdateWidget(covariant HomeSpendBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.groups.any((g) => g.key == _selected)) _selected = null;
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  void _select(String key) =>
      setState(() => _selected = _selected == key ? null : key);

  BigInt get _total =>
      widget.groups.fold(BigInt.zero, (sum, group) => sum + group.amount);

  void _tapBar(double x, double width) {
    final total = _total;
    if (total <= BigInt.zero || width <= 0) return;
    var end = 0.0;
    for (final group in widget.groups) {
      end += group.amount.toDouble() / total.toDouble() * width;
      if (x <= end) {
        _select(group.key);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = _total;
    final selected = widget.groups.where((g) => g.key == _selected).firstOrNull;
    final muted = theme.colorScheme.onSurfaceVariant;
    final subtitle = theme.textTheme.bodySmall?.copyWith(color: muted);
    String money(BigInt value) =>
        widget.hidden ? maskedAmount : formatAmount(value, widget.currency);

    final bar = SizedBox(
      height: _height,
      child: widget.hidden
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(_height / 2),
              ),
            )
          : Semantics(
              image: true,
              label: 'Distribución de gastos por categoría',
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, box) => GestureDetector(
                    key: const ValueKey('home-spend-bar-touch'),
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (event) =>
                        _tapBar(event.localPosition.dx, box.maxWidth),
                    child: AnimatedBuilder(
                      key: const ValueKey('home-spend-reveal'),
                      animation: _entrance,
                      builder: (context, _) => CustomPaint(
                        size: Size(box.maxWidth, _height),
                        painter: _SpendBarPainter(
                          groups: widget.groups,
                          progress: Curves.easeOutCubic.transform(
                            _entrance.value,
                          ),
                          selected: _selected,
                          track: theme.colorScheme.surfaceContainerHighest,
                          gap: _gap,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );

    // Con letra grande el porcentaje y el importe bajan bajo el nombre.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget row(HomeExpenseGroup group) {
      final active = _selected == null || group.key == _selected;
      final figures = [
        if (!widget.hidden) ...[
          Text(formatPercent(group.amount, total), style: subtitle),
          const SizedBox(width: 12),
        ],
        Text(money(group.amount), style: theme.textTheme.labelLarge),
      ];
      final label = Text(
        group.label,
        maxLines: large ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: group.key == _selected
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      );
      return Semantics(
        selected: group.key == _selected,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _select(group.key),
          child: AnimatedOpacity(
            opacity: active ? 1 : .45,
            duration: motionDuration(context, PistoMotion.standard),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: group.color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: large
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              label,
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: figures.reversed.toList(),
                              ),
                            ],
                          )
                        : label,
                  ),
                  if (!large) ...figures,
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        bar,
        const SizedBox(height: 10),
        for (final group in widget.groups) row(group),
        const SizedBox(height: 4),
        Semantics(
          liveRegion: true,
          child: Text(
            widget.hidden
                ? 'Importes ocultos'
                : selected == null
                ? 'Distribución de tus gastos del mes'
                : '${selected.label} · ${formatPercent(selected.amount, total)} del gasto mensual',
            style: subtitle,
          ),
        ),
      ],
    );
  }
}

/// Los tramos de la barra, con un pequeño hueco entre ellos y las puntas
/// redondeadas. [progress] (0–1) es cuánto de la barra se ha dibujado.
class _SpendBarPainter extends CustomPainter {
  const _SpendBarPainter({
    required this.groups,
    required this.progress,
    required this.selected,
    required this.track,
    required this.gap,
  });
  final List<HomeExpenseGroup> groups;
  final double progress;
  final String? selected;
  final Color track;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final whole = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas.drawRRect(whole, Paint()..color = track);
    final total = groups.fold(BigInt.zero, (sum, g) => sum + g.amount);
    if (total <= BigInt.zero) return;
    canvas.save();
    // Lo dibujado hasta ahora, recortado con las puntas redondas de la barra.
    canvas.clipRRect(whole);
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
    var start = 0.0;
    for (final (index, group) in groups.indexed) {
      final width = group.amount.toDouble() / total.toDouble() * size.width;
      final last = index == groups.length - 1;
      final dimmed = selected != null && group.key != selected;
      final rect = Rect.fromLTWH(
        start,
        0,
        (width - (last ? 0 : gap)).clamp(0, size.width),
        size.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        Paint()..color = group.color.withValues(alpha: dimmed ? .28 : 1),
      );
      start += width;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpendBarPainter old) =>
      progress != old.progress ||
      selected != old.selected ||
      track != old.track ||
      groups != old.groups;
}
