import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../motion/haptics.dart';
import '../motion/motion.dart';
import '../theme/tokens.g.dart';
import 'pisto_loader.dart';

class NavItem {
  const NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.glyph,
  });
  final String label;
  final IconData icon, selectedIcon;

  /// Dibujo propio de la pestaña: en línea cuando está apagada y relleno cuando
  /// está activa (Lucide solo trae la versión en línea). Sin él se usan
  /// [icon] y [selectedIcon].
  final NavGlyph? glyph;
}

/// Los dibujos de las pestañas principales, con versión en línea y rellena.
enum NavGlyph { wallet, movements, statistics, more }

/// Colores de la barra: una isla de tinta sobre el papel (en oscuro, un tono
/// más claro que el fondo) con la pestaña activa en una píldora de papel.
class _BarColors {
  _BarColors(ColorScheme scheme)
    : dark = scheme.brightness == Brightness.dark,
      bar = scheme.brightness == Brightness.dark
          ? scheme.surfaceContainerHighest
          : scheme.onSurface,
      pill = scheme.brightness == Brightness.dark
          ? scheme.onSurface
          : scheme.surface,
      selected = scheme.brightness == Brightness.dark
          ? scheme.surface
          : scheme.onSurface,
      idle = scheme.brightness == Brightness.dark
          ? scheme.onSurfaceVariant
          : scheme.surface.withValues(alpha: .62),
      label = scheme.brightness == Brightness.dark
          ? scheme.onSurface
          : scheme.surface;
  final bool dark;
  final Color bar, pill, selected, idle, label;
}

const double newMovementButtonSize = 48;
const double _barTop = 12;
const double _barBottom = 12;
const double _islandHeight = 60;
const double _islandRadius = 30;
const double _islandPadding = 6;
const double _pillRadius = 16;

/// La píldora envuelve solo el icono de la pestaña activa (ancha y baja); el
/// nombre va debajo, fuera de ella, con todo el ancho de la pestaña. Metido
/// dentro de una píldora de 64 px, «Estadísticas» quedaba apretado.
const double _pillWidth = 54;
const double _pillHeight = 32;

/// Cuánto sube el icono activo para dejar sitio a su nombre.
const double _iconLift = 7;
const double _fadeHeight = 24;

/// Lo que la píldora de espera sobresale por encima de la isla.
const double _waitingLift = _fadeHeight + 4;

/// One floating island with equally spaced slots; the action shares their baseline.
class PistoNavBar extends StatelessWidget {
  const PistoNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.onCreate,
    this.creating = false,
    this.waiting = false,
    this.waitingNote = true,
    this.onPlay,
  }) : assert(items.length > 0);
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;
  final VoidCallback? onCreate;

  /// La hoja de nuevo movimiento está abierta: el «+» se vuelve «×».
  final bool creating;

  /// El servidor aún no contesta: las demás pestañas y el «+» se ven apagados
  /// (siguen recibiendo el toque para explicar por qué) y una píldora lo dice.
  final bool waiting;

  /// Mostrar la píldora con [waiting]. Se esconde cuando un aviso ya lo dice.
  final bool waitingNote;

  /// Abre «Junta pisto» desde la píldora de espera. Con él la barra crece lo
  /// que sobresale la píldora, para que el toque llegue (fuera de sus límites
  /// un widget no recibe toques).
  final VoidCallback? onPlay;

  List<BoxShadow> _shadows(bool dark) => dark
      ? const []
      : [
          BoxShadow(
            color: PistoTokens.brandInk.withValues(alpha: .22),
            blurRadius: 20,
            offset: const Offset(0, 8),
            spreadRadius: -6,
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
    final note = waiting && waitingNote;
    final lift = note && onPlay != null ? _waitingLift : 0.0;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: lift + _barTop + _islandHeight + _barBottom,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: lift,
              bottom: 0,
              child: _island(
                context,
                scheme: scheme,
                dark: dark,
                paper: paper,
                half: half,
                hasAction: hasAction,
                slots: slots,
                slotIndex: slotIndex,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: lift - _waitingLift,
              child: Center(
                child: AnimatedSwitcher(
                  duration: motionDuration(context, PistoMotion.standard),
                  child: note
                      ? _WaitingPill(
                          key: const ValueKey('waiting'),
                          onPlay: onPlay,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _island(
    BuildContext context, {
    required ColorScheme scheme,
    required bool dark,
    required Color paper,
    required int half,
    required bool hasAction,
    required int slots,
    required int Function(int) slotIndex,
  }) => Stack(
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
              color: _BarColors(scheme).bar,
              borderRadius: BorderRadius.circular(_islandRadius),
              border: dark ? Border.all(color: scheme.outlineVariant) : null,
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
                    final indicatorWidth = math.min(_pillWidth, width - 4);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (index >= 0 && index < items.length)
                          // Se desliza con un resorte: llega, se pasa un
                          // poco y se asienta bajo la pestaña elegida.
                          AnimatedPositioned(
                            duration: motionDuration(
                              context,
                              PistoMotion.springDuration,
                            ),
                            curve: PistoMotion.spring,
                            left:
                                slotIndex(index) * width +
                                (width - indicatorWidth) / 2,
                            // Centrada en el icono activo, que sube
                            // [_iconLift] para dejar sitio al nombre.
                            top:
                                box.maxHeight / 2 - _iconLift - _pillHeight / 2,
                            width: indicatorWidth,
                            height: _pillHeight,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: _BarColors(scheme).pill,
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
                                      open: creating,
                                      waiting: waiting,
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: _NavButton(
                                  item: items[i],
                                  selected: i == index,
                                  waiting: waiting && i != index,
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
  );
}

/// «Despertando el servidor…» sobre la barra, mientras las pestañas esperan.
/// Con [onPlay] lleva al lado «Jugar»: la espera es justo cuando sirve el juego.
class _WaitingPill extends StatelessWidget {
  const _WaitingPill({super.key, this.onPlay});
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = _BarColors(scheme);
    final label = theme.textTheme.labelMedium;
    final status = Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 12,
            child: PistoLoader(
              size: 12,
              color: colors.label,
              label: 'Esperando al servidor',
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Despertando el servidor…',
            style: label?.copyWith(
              color: colors.label,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    final play = onPlay;
    return Material(
      color: colors.bar,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      elevation: colors.dark ? 0 : 4,
      shadowColor: PistoTokens.brandInk.withValues(alpha: .4),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          play == null ? 5 : 2,
          play == null ? 12 : 2,
          play == null ? 5 : 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            status,
            if (play != null) ...[
              const SizedBox(width: 6),
              Semantics(
                button: true,
                label: 'Jugar Junta pisto mientras despierta',
                excludeSemantics: true,
                child: Material(
                  color: scheme.primary,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () {
                      Haptics.selection();
                      play();
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.play,
                            size: 16,
                            color: scheme.onPrimary,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'Jugar',
                            style: label?.copyWith(
                              color: scheme.onPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Integrated action: no separate floating layer, cutout or surrounding ring.
///
/// Al tocarlo suelta un destello de su color que se expande y se desvanece, y
/// mientras la hoja de nuevo movimiento está abierta ([open]) el «+» gira hasta
/// ser un «×»; al cerrarla vuelve, con el resorte de la app.
class NewMovementButton extends StatefulWidget {
  const NewMovementButton({
    super.key,
    required this.onPressed,
    this.open = false,
    this.waiting = false,
  });
  final VoidCallback onPressed;
  final bool open;

  /// Aún no se puede registrar: se ve apagado, sin el color de acción.
  final bool waiting;

  @override
  State<NewMovementButton> createState() => _NewMovementButtonState();
}

class _NewMovementButtonState extends State<NewMovementButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  void _press() {
    if (!reduceMotion(context) && !widget.waiting) _burst.forward(from: 0);
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: newMovementButtonSize,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // El destello: un aro del color de acción que crece y se apaga.
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _burst,
              builder: (context, _) {
                final t = Curves.easeOutCubic.transform(_burst.value);
                if (_burst.value == 0 || _burst.value == 1) {
                  return const SizedBox.shrink();
                }
                final size = newMovementButtonSize * (1 + t * 1.4);
                return Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: .35 * (1 - t)),
                    shape: BoxShape.circle,
                  ),
                );
              },
            ),
          ),
          IconButton.filled(
            tooltip: widget.waiting
                ? 'Registrar movimiento (esperando al servidor)'
                : 'Registrar movimiento',
            onPressed: _press,
            style: IconButton.styleFrom(
              backgroundColor: widget.waiting
                  ? Color.lerp(
                      _BarColors(scheme).bar,
                      _BarColors(scheme).idle,
                      .3,
                    )
                  : scheme.primary,
              foregroundColor: widget.waiting
                  ? _BarColors(scheme).idle
                  : scheme.onPrimary,
              fixedSize: const Size.square(newMovementButtonSize),
              minimumSize: const Size.square(newMovementButtonSize),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const CircleBorder(),
            ),
            icon: AnimatedRotation(
              turns: widget.open ? .125 : 0,
              duration: motionDuration(context, PistoMotion.springDuration),
              curve: PistoMotion.spring,
              child: const Icon(LucideIcons.plus, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatefulWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
    this.waiting = false,
  });
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  /// Se abre cuando conteste el servidor: se ve apagada.
  final bool waiting;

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
    final colors = _BarColors(scheme);
    final color = widget.selected ? colors.selected : colors.idle;
    final item = widget.item;
    return Tooltip(
      message: item.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: item.label,
        hint: widget.waiting ? 'Disponible cuando responda el servidor' : null,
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
          child: AnimatedOpacity(
            opacity: widget.waiting ? .38 : 1,
            duration: motionDuration(context, PistoMotion.standard),
            child: Center(
              child: AnimatedScale(
                scale: _pressed ? .86 : 1,
                duration: motionDuration(context, PistoMotion.fast),
                curve: PistoMotion.curve,
                // La pestaña activa dice su nombre: el icono sube y el nombre
                // aparece debajo, con el mismo resorte que la píldora. Las demás
                // quedan solo con su icono, centrado.
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.selected ? 1 : 0),
                  duration: motionDuration(context, PistoMotion.springDuration),
                  curve: PistoMotion.spring,
                  builder: (context, shown, _) {
                    final visible = shown.clamp(0.0, 1.0);
                    return SizedBox.expand(
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          Transform.translate(
                            offset: Offset(0, -_iconLift * shown),
                            child: ScaleTransition(
                              scale: _popScale,
                              child: TweenAnimationBuilder<Color?>(
                                tween: ColorTween(end: color),
                                duration: motionDuration(
                                  context,
                                  PistoMotion.standard,
                                ),
                                builder: (context, value, _) =>
                                    item.glyph == null
                                    ? Icon(
                                        widget.selected
                                            ? item.selectedIcon
                                            : item.icon,
                                        color: value,
                                        size: 22,
                                      )
                                    : CustomPaint(
                                        size: const Size.square(22),
                                        painter: _GlyphPainter(
                                          item.glyph!,
                                          value ?? color,
                                          filled: widget.selected,
                                          hole: colors.pill,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (visible > 0)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Align(
                                  alignment: const Alignment(0, 1),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      1,
                                      0,
                                      1,
                                      2,
                                    ),
                                    child: Opacity(
                                      opacity: visible,
                                      child: Transform.translate(
                                        offset: Offset(0, 4 * (1 - shown)),
                                        // Nombres largos («Estadísticas») se
                                        // encogen un poco antes que cortarse.
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            item.label,
                                            maxLines: 1,
                                            textScaler: TextScaler.noScaling,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              height: 1,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -.1,
                                              color: colors.label,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Los dibujos de [NavGlyph] sobre una cuadrícula de 24, con el trazo de 2 px y
/// puntas redondas de Lucide. [filled] pinta la versión activa; [hole] es el
/// color de lo que se recorta dentro del relleno (la píldora de detrás).
class _GlyphPainter extends CustomPainter {
  _GlyphPainter(
    this.glyph,
    this.color, {
    required this.filled,
    required this.hole,
  });
  final NavGlyph glyph;
  final Color color, hole;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = filled ? 2.6 : 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    final cut = Paint()..color = hole;
    RRect box(double x, double y, double w, double h, double r) =>
        RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r));
    switch (glyph) {
      case NavGlyph.wallet:
        if (filled) {
          canvas.drawRRect(box(3, 6, 18, 13, 3), fill);
          canvas.drawRect(const Rect.fromLTRB(3, 9.6, 21, 11.2), cut);
          canvas.drawCircle(const Offset(16.5, 14.8), 1.6, cut);
        } else {
          canvas.drawRRect(box(3, 6, 18, 13, 3), stroke);
          canvas.drawLine(const Offset(3, 10), const Offset(21, 10), stroke);
          canvas.drawCircle(const Offset(16.5, 14.5), 1.2, fill);
        }
      case NavGlyph.movements:
        canvas.drawPath(
          Path()
            ..moveTo(4, 8)
            ..lineTo(19, 8)
            ..lineTo(15, 4)
            ..moveTo(20, 16)
            ..lineTo(5, 16)
            ..lineTo(9, 20),
          stroke,
        );
      case NavGlyph.statistics:
        if (filled) {
          canvas.drawRRect(box(3, 12, 4, 9, 2), fill);
          canvas.drawRRect(box(10, 4, 4, 17, 2), fill);
          canvas.drawRRect(box(17, 9, 4, 12, 2), fill);
        } else {
          canvas.drawLine(const Offset(5, 20), const Offset(5, 13), stroke);
          canvas.drawLine(const Offset(12, 20), const Offset(12, 5), stroke);
          canvas.drawLine(const Offset(19, 20), const Offset(19, 10), stroke);
        }
      case NavGlyph.more:
        for (final (x, y) in const [
          (4.0, 4.0),
          (13.5, 4.0),
          (4.0, 13.5),
          (13.5, 13.5),
        ]) {
          canvas.drawRRect(box(x, y, 6.5, 6.5, 2), filled ? fill : stroke);
        }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.filled != filled ||
      old.hole != hole;
}
