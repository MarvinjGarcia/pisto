import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/haptics.dart';
import '../motion/motion.dart';
import '../theme/tokens.g.dart';

class NavItem {
  const NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
  final String label;
  final IconData icon, selectedIcon;
}

const double newMovementButtonSize = 44;
const double _barTop = 12;
const double _barBottom = 12;
const double _islandHeight = 60;
const double _islandRadius = 23;
const double _islandPadding = 6;
const double _pillRadius = 13;
const double _pillSize = 40;
const double _fadeHeight = 24;

/// One floating island with equally spaced slots; the action shares their baseline.
class PistoNavBar extends StatelessWidget {
  const PistoNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.onCreate,
  }) : assert(items.length > 0);
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;
  final VoidCallback? onCreate;

  List<BoxShadow> _shadows(bool dark) => dark
      ? const []
      : [
          BoxShadow(
            color: PistoTokens.brandInk.withValues(alpha: .05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
          BoxShadow(
            color: PistoTokens.brandInk.withValues(alpha: .08),
            blurRadius: 18,
            offset: const Offset(0, 6),
            spreadRadius: -4,
          ),
        ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final paper = Theme.of(context).scaffoldBackgroundColor;
    final half = (items.length + 1) ~/ 2;
    final hasAction = onCreate != null;
    final slots = items.length + (hasAction ? 1 : 0);
    int slotIndex(int i) => i + (hasAction && i >= half ? 1 : 0);
    return SafeArea(
      top: false,
      child: SizedBox(
        height: _barTop + _islandHeight + _barBottom,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: -_fadeHeight,
              height: _fadeHeight,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        paper.withValues(alpha: 0),
                        paper.withValues(alpha: .85),
                        paper,
                      ],
                      stops: const [0, .6, 1],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, _barTop, 16, _barBottom),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(_islandRadius),
                    border: Border.all(
                      color: dark
                          ? Color.lerp(
                              scheme.outlineVariant,
                              scheme.outline,
                              .2,
                            )!
                          : scheme.outlineVariant,
                    ),
                    boxShadow: _shadows(dark),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(_islandRadius),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(_islandPadding),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final width = box.maxWidth / slots;
                          final indicatorWidth = math.min(_pillSize, width - 4);
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              if (index >= 0 && index < items.length)
                                AnimatedPositioned(
                                  duration: motionDuration(
                                    context,
                                    PistoMotion.standard,
                                  ),
                                  curve: PistoMotion.curve,
                                  left:
                                      slotIndex(index) * width +
                                      (width - indicatorWidth) / 2,
                                  top: (box.maxHeight - _pillSize) / 2,
                                  width: indicatorWidth,
                                  height: _pillSize,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(
                                        _pillRadius,
                                      ),
                                    ),
                                  ),
                                ),
                              Row(
                                children: [
                                  for (var i = 0; i < items.length; i++) ...[
                                    if (hasAction && i == half)
                                      Expanded(
                                        child: Center(
                                          child: NewMovementButton(
                                            onPressed: onCreate!,
                                          ),
                                        ),
                                      ),
                                    Expanded(
                                      child: _NavButton(
                                        item: items[i],
                                        selected: i == index,
                                        onTap: () => onSelected(i),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Integrated action: no separate floating layer, cutout or surrounding ring.
class NewMovementButton extends StatelessWidget {
  const NewMovementButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: newMovementButtonSize,
    child: IconButton.filled(
      tooltip: 'Registrar movimiento',
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        fixedSize: const Size.square(newMovementButtonSize),
        minimumSize: const Size.square(newMovementButtonSize),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: const Icon(Icons.add, size: 24),
    ),
  );
}

class _NavButton extends StatefulWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton>
    with SingleTickerProviderStateMixin {
  /// Pequeño rebote del icono al volverse la pestaña activa. Empieza en 1
  /// (reposo): una pestaña que nace activa no rebota.
  late final AnimationController _pop = AnimationController(
    vsync: this,
    value: 1,
  );
  late final Animation<double> _popScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: .7,
        end: 1.16,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 60,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.16,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 40,
    ),
  ]).animate(_pop);
  bool _pressed = false;

  @override
  void didUpdateWidget(_NavButton old) {
    super.didUpdateWidget(old);
    if (!old.selected && widget.selected) {
      _pop.duration = motionDuration(
        context,
        const Duration(milliseconds: 280),
      );
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _tap() {
    // Un toque sobre la pestaña activa solo refresca: sin vibración.
    if (!widget.selected) Haptics.selection();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = widget.selected ? scheme.onSurface : scheme.onSurfaceVariant;
    final item = widget.item;
    return Tooltip(
      message: item.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: item.label,
        excludeSemantics: true,
        child: InkWell(
          onTap: _tap,
          onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
          // La respuesta al toque es el icono que se encoge; el resto de
          // estados (foco de teclado) conserva una marca discreta.
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? scheme.onSurface.withValues(alpha: .08)
                : Colors.transparent,
          ),
          child: Center(
            child: AnimatedScale(
              scale: _pressed ? .86 : 1,
              duration: motionDuration(context, PistoMotion.fast),
              curve: PistoMotion.curve,
              child: ScaleTransition(
                scale: _popScale,
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: color),
                  duration: motionDuration(context, PistoMotion.standard),
                  builder: (context, value, _) => Icon(
                    widget.selected ? item.selectedIcon : item.icon,
                    color: value,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
