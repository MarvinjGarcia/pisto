import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/charts/chart_format.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';
import '../../core/money_format.dart';
import '../../core/privacy.dart';
import '../categories/category.dart';
import '../statistics/statistics_repository.dart';

class HomeExpenseGroup {
  const HomeExpenseGroup(this.key, this.label, this.amount, this.color);
  final String key, label;
  final BigInt amount;
  final Color color;
}

/// At most three slices: two leading categories and the exact remaining sum.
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
  final palette = dark
      ? const [Color(0xff8cba99), Color(0xffd8b56b), Color(0xff929d87)]
      : const [Color(0xff426049), Color(0xffc49646), Color(0xff929d87)];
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
        dark ? const Color(0xff687362) : const Color(0xffb7bcae),
      ),
    );
  }
  return result;
}

class HomeExpenseRing extends StatefulWidget {
  const HomeExpenseRing({
    super.key,
    required this.groups,
    required this.currency,
    required this.hidden,
  });
  final List<HomeExpenseGroup> groups;
  final String currency;
  final bool hidden;
  @override
  State<HomeExpenseRing> createState() => _HomeExpenseRingState();
}

class _HomeExpenseRingState extends State<HomeExpenseRing>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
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
  void didUpdateWidget(covariant HomeExpenseRing oldWidget) {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.groups.fold(
      BigInt.zero,
      (sum, group) => sum + group.amount,
    );
    final selected = widget.groups.where((g) => g.key == _selected).firstOrNull;
    String money(BigInt value) =>
        widget.hidden ? maskedAmount : formatAmount(value, widget.currency);
    final subtitle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final selectedIndex = selected == null
        ? null
        : widget.groups.indexOf(selected);

    Widget legend() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in widget.groups)
          Semantics(
            selected: group.key == _selected,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _select(group.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: group.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: subtitle?.copyWith(
                              fontWeight: group.key == _selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            money(group.amount),
                            style: theme.textTheme.labelLarge,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );

    Widget ring(double size) => SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!widget.hidden)
            Semantics(
              image: true,
              label: 'Distribución de gastos por categoría',
              child: ExcludeSemantics(
                child: GestureDetector(
                  key: const ValueKey('home-expense-ring-touch'),
                  onTapUp: (event) {
                    final offset =
                        event.localPosition - Offset(size / 2, size / 2);
                    if (offset.distance < size / 2 - 32 ||
                        offset.distance > size / 2) {
                      return;
                    }
                    final angle =
                        (math.atan2(offset.dy, offset.dx) + math.pi / 2) %
                        (2 * math.pi);
                    var end = 0.0;
                    for (final group in widget.groups) {
                      end +=
                          group.amount.toDouble() /
                          total.toDouble() *
                          2 *
                          math.pi;
                      if (angle <= end) {
                        _select(group.key);
                        break;
                      }
                    }
                  },
                  child: AnimatedBuilder(
                    key: const ValueKey('home-ring-reveal'),
                    animation: _entrance,
                    builder: (context, _) => CustomPaint(
                      size: Size.square(size),
                      painter: _ExpenseRingPainter(
                        widget.groups,
                        Curves.easeOutCubic.transform(_entrance.value),
                        selectedIndex,
                        theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (widget.hidden)
            CustomPaint(
              size: Size.square(size),
              painter: _ExpenseRingPainter(
                const [],
                1,
                null,
                theme.colorScheme.outlineVariant,
              ),
            ),
          IgnorePointer(
            child: SizedBox(
              width: size - 52,
              child: ContentTransition(
                changeKey: (selected?.key, widget.hidden),
                offset: const Offset(0, .035),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      selected?.label ?? 'Gastos del mes',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: subtitle,
                    ),
                    const SizedBox(height: 5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        money(selected?.amount ?? total),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.5,
                        ),
                      ),
                    ),
                    if (!widget.hidden) ...[
                      const SizedBox(height: 5),
                      Text(
                        formatPercent(selected?.amount ?? total, total),
                        style: subtitle,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
                constraints.maxWidth < 290) {
              return Column(
                children: [
                  Center(child: ring(180)),
                  const SizedBox(height: 10),
                  legend(),
                ],
              );
            }
            return Row(
              children: [
                ring(constraints.maxWidth < 340 ? 148 : 172),
                const SizedBox(width: 12),
                Expanded(child: legend()),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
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

class _ExpenseRingPainter extends CustomPainter {
  const _ExpenseRingPainter(
    this.groups,
    this.progress,
    this.selected,
    this.track,
  );
  final List<HomeExpenseGroup> groups;
  final double progress;
  final int? selected;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 13;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13;
    canvas.drawCircle(
      center,
      radius,
      paint..color = track.withValues(alpha: .35),
    );
    final total = groups.fold(BigInt.zero, (sum, group) => sum + group.amount);
    if (total <= BigInt.zero) return;
    var start = -math.pi / 2;
    var consumed = 0.0;
    for (final (index, group) in groups.indexed) {
      final fraction = group.amount.toDouble() / total.toDouble();
      final angle = fraction * math.pi * 2;
      final visible = (progress - consumed).clamp(0.0, fraction) * math.pi * 2;
      final gap = groups.length == 1 ? 0.0 : math.min(.035, angle * .15);
      if (visible > gap) {
        paint
          ..color = group.color.withValues(
            alpha: selected == null || selected == index ? 1 : .35,
          )
          ..strokeWidth = selected == index ? 17 : 13;
        canvas.drawArc(rect, start + gap / 2, visible - gap, false, paint);
      }
      start += angle;
      consumed += fraction;
    }
  }

  @override
  bool shouldRepaint(_ExpenseRingPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.groups != groups ||
      old.track != track;
}
