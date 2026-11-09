import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/haptics.dart';
import '../motion/motion.dart';
import '../theme/pisto_theme.dart' show pistoFabRadius;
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

/// Tamaño del botón «+» y espacio central que evita tapar las pestañas.
const double newMovementButtonSize = 64;
const double _fabGap = newMovementButtonSize + 16;

/// Medidas de la isla. Las curvas son concéntricas: el radio de la píldora es
/// el de la isla menos el borde y el relleno interior.
const double _barTop = 16;
const double _barBottom = 12;
const double _islandHeight = 64;
const double _islandRadius = 28;
const double _islandBorder = 1;
const double _islandPadding = 6;
const double _pillRadius = _islandRadius - _islandBorder - _islandPadding;
const double _pillMaxWidth = 56;

/// Cuánto sobresale el «+» por encima de la isla y el grosor del anillo de color
/// papel que lo separa de ella (la «muesca»).
const double _fabRaise = 10;
const double _fabRing = 5;

/// Altura del desvanecido que suaviza el corte del contenido sobre la isla.
const double _fadeHeight = 28;

/// Ubicación del botón «+»: acoplado a la isla y elevado [_fabRaise] sobre su
/// borde superior. El anillo es simétrico, así que el centro es el mismo.
class LoweredCenterDocked extends FloatingActionButtonLocation {
  const LoweredCenterDocked({
    this.drop = _barTop + newMovementButtonSize / 2 - _fabRaise,
  });

  /// Cuánto baja respecto de la ubicación acoplada estándar.
  final double drop;

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    final docked = FloatingActionButtonLocation.centerDocked.getOffset(
      geometry,
    );
    final safe = math.max(
      geometry.minViewPadding.bottom,
      geometry.minInsets.bottom,
    );
    final lowest =
        geometry.scaffoldSize.height -
        geometry.floatingActionButtonSize.height -
        safe;
    return Offset(docked.dx, math.min(docked.dy + drop, lowest));
  }

  @override
  String toString() => 'LoweredCenterDocked($drop)';
}

/// Isla de navegación separada de los bordes de la pantalla. La pestaña activa
/// la marca una píldora de tinta que se desliza (igual que la selección de los
/// chips); el amarillo queda solo para el botón «+». Los nombres de las
/// pestañas siguen disponibles para accesibilidad y pulsación prolongada.
class PistoNavBar extends StatelessWidget {
  const PistoNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.gap = false,
  });
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;
  final bool gap;

  /// Dos capas teñidas de tinta (contacto + difusa) para que la isla flote sobre
  /// el papel sin ensuciarlo de gris. En oscuro, ninguna: una sombra negra sobre
  /// un fondo casi negro solo se ve como una mancha bajo la barra, así que la
  /// isla se separa con su fondo algo más claro y un borde más marcado.
  List<BoxShadow> _shadows(bool dark) => dark
      ? const []
      : [
          BoxShadow(
            color: PistoTokens.brandInk.withValues(alpha: .08),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
          BoxShadow(
            color: PistoTokens.brandInk.withValues(alpha: .20),
            blurRadius: 22,
            offset: const Offset(0, 10),
            spreadRadius: -6,
          ),
        ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final paper = Theme.of(context).scaffoldBackgroundColor;
    final half = (items.length + 1) ~/ 2;
    Widget slot(int i) => Expanded(
      child: _NavButton(
        item: items[i],
        selected: i == index,
        onTap: () => onSelected(i),
      ),
    );
    return SafeArea(
      top: false,
      child: SizedBox(
        height: _barTop + _islandHeight + _barBottom,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // El contenido termina justo sobre la barra: este degradado, pintado
            // hacia arriba fuera de sus límites, lo disuelve en el papel en vez de
            // cortar el texto por la mitad. No intercepta toques.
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
                padding: const EdgeInsets.fromLTRB(20, _barTop, 20, _barBottom),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(_islandRadius),
                    border: Border.all(
                      color: dark
                          ? Color.lerp(
                              scheme.outlineVariant,
                              scheme.outline,
                              .25,
                            )!
                          : scheme.outlineVariant,
                      width: _islandBorder,
                    ),
                    boxShadow: _shadows(dark),
                  ),
                  child: Stack(
                    children: [
                      Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(
                          _islandRadius - _islandBorder,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Padding(
                          padding: const EdgeInsets.all(_islandPadding),
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final reserved = gap ? _fabGap : 0.0;
                              final slotWidth =
                                  (box.maxWidth - reserved) / items.length;
                              double slotLeft(int i) =>
                                  i * slotWidth +
                                  (gap && i >= half ? _fabGap : 0);
                              final pillWidth = math.max(
                                0.0,
                                math.min(_pillMaxWidth, slotWidth - 4),
                              );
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
                                          slotLeft(index) +
                                          (slotWidth - pillWidth) / 2,
                                      top: 0,
                                      bottom: 0,
                                      width: pillWidth,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: scheme.onSurface,
                                          borderRadius: BorderRadius.circular(
                                            _pillRadius,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Row(
                                    children: [
                                      for (
                                        var i = 0;
                                        i < items.length;
                                        i++
                                      ) ...[
                                        if (gap && i == half)
                                          const SizedBox(width: _fabGap),
                                        slot(i),
                                      ],
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      if (dark)
                        Positioned(
                          top: 0,
                          left: _islandRadius,
                          right: _islandRadius,
                          height: 1,
                          child: IgnorePointer(
                            child: ColoredBox(
                              color: const Color(0xFFFFFFFF)
                                  .withValues(alpha: .07),
                            ),
                          ),
                        ),
                    ],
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

/// Botón «+» de la barra: el botón de acción de la app rodeado de un anillo del
/// color del papel. Donde se solapa con la isla, el anillo la «corta» y el botón
/// queda encajado en ella en vez de tapándola.
class NewMovementButton extends StatelessWidget {
  const NewMovementButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(pistoFabRadius + _fabRing),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_fabRing),
        child: FloatingActionButton(
          tooltip: 'Registrar movimiento',
          backgroundColor: theme.colorScheme.primary,
          foregroundColor: theme.colorScheme.onPrimary,
          onPressed: onPressed,
          child: const Icon(Icons.add, size: 34),
        ),
      ),
    );
  }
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
    // Sobre la píldora de tinta el icono va en el color del papel.
    final color = widget.selected ? scheme.surface : scheme.onSurfaceVariant;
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
                    size: 24,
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
