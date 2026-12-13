import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../motion/haptics.dart';
import '../motion/motion.dart';
import '../theme/semantic_colors.dart';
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

const double newMovementButtonSize = 52;
const double _barTop = 10;
const double _barBottom = 16;
const double _barSide = 20;
const double _islandHeight = 62;
const double _islandRadius = 31;
const double _islandPadding = 9;
const double _tabHeight = 44;
const double _fadeHeight = 24;

/// Lo que la píldora de espera sobresale por encima de la isla.
const double _waitingLift = _fadeHeight + 4;

/// Los atajos del «+»: el tipo de movimiento, su nombre, su icono y dónde
/// quedan respecto al centro del botón (en abanico, el del medio más alto).
const _shortcuts = [
  ('expense', 'Gasto', LucideIcons.arrowDown, Offset(-96, -81)),
  ('transfer', 'Transferir', LucideIcons.arrowLeftRight, Offset(0, -117)),
  ('income', 'Ingreso', LucideIcons.arrowUp, Offset(96, -81)),
];

ValueKey<String> newMovementShortcutKey(String kind) =>
    ValueKey<String>('new-movement-$kind');

/// Una isla de tinta que flota abajo. La pestaña activa es una píldora de papel
/// con su icono y su nombre; las demás, solo el icono. Al cambiar de pestaña la
/// píldora se abre en la nueva y se cierra en la anterior con el resorte de la
/// app. En medio, el «+»: con [onCreateKind] abre tres atajos en abanico
/// (gasto, transferencia, ingreso) y gira hasta ser una «×».
class PistoNavBar extends StatefulWidget {
  const PistoNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.onCreate,
    this.onCreateKind,
    this.onFanChanged,
    this.creating = false,
    this.waiting = false,
    this.waitingNote = true,
    this.onPlay,
  }) : assert(items.length > 0);
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;

  /// El «+» sin atajos (o mientras el servidor duerme, para explicarlo).
  final VoidCallback? onCreate;

  /// Con él, el «+» abre los atajos y este recibe el tipo elegido.
  final ValueChanged<String>? onCreateKind;

  /// Avisa cuando los atajos se abren o se cierran (el botón atrás los cierra
  /// a ellos, no la pestaña).
  final ValueChanged<bool>? onFanChanged;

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

  @override
  State<PistoNavBar> createState() => _PistoNavBarState();
}

class _PistoNavBarState extends State<PistoNavBar>
    with SingleTickerProviderStateMixin {
  final _fan = OverlayPortalController();
  final _anchor = LayerLink();
  late final AnimationController _fanMotion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 200),
  );

  bool get _fanOpen =>
      _fan.isShowing && _fanMotion.status != AnimationStatus.reverse;

  @override
  void dispose() {
    _fanMotion.dispose();
    super.dispose();
  }

  void _toggleFan() {
    if (_fanOpen) {
      _closeFan();
    } else {
      Haptics.selection();
      setState(_fan.show);
      widget.onFanChanged?.call(true);
      _fanMotion.duration = motionDuration(
        context,
        const Duration(milliseconds: 380),
      );
      _fanMotion.forward(from: 0);
    }
  }

  Future<void> _closeFan() async {
    if (!_fan.isShowing) return;
    _fanMotion.reverseDuration = motionDuration(
      context,
      const Duration(milliseconds: 200),
    );
    await _fanMotion.reverse();
    if (mounted) setState(_fan.hide);
    widget.onFanChanged?.call(false);
  }

  void _pick(String kind) {
    _closeFan();
    widget.onCreateKind?.call(kind);
  }

  void _pressCreate() {
    if (widget.onCreateKind != null && !widget.waiting) {
      _toggleFan();
    } else {
      widget.onCreate?.call();
    }
  }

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
    final note = widget.waiting && widget.waitingNote;
    final lift = note && widget.onPlay != null ? _waitingLift : 0.0;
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
              child: _island(context, scheme: scheme, dark: dark, paper: paper),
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
                          onPlay: widget.onPlay,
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
  }) {
    final items = widget.items;
    final half = (items.length + 1) ~/ 2;
    final hasAction = widget.onCreate != null || widget.onCreateKind != null;
    Widget tab(int i, double labelRoom) => _NavButton(
      item: items[i],
      labelRoom: labelRoom,
      selected: i == widget.index,
      waiting: widget.waiting && i != widget.index,
      onTap: () {
        _closeFan();
        widget.onSelected(i);
      },
    );
    return Stack(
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
            padding: const EdgeInsets.fromLTRB(
              _barSide,
              _barTop,
              _barSide,
              _barBottom,
            ),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: _islandPadding,
                  ),
                  // Las pestañas apagadas miden lo que su icono; lo que sobra es
                  // para el nombre de la activa (sin cortarlo a la mitad).
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final room =
                          constraints.maxWidth -
                          _tabHeight * (items.length - 1) -
                          (hasAction ? newMovementButtonSize : 0) -
                          // La píldora: márgenes, icono y separación.
                          11 -
                          22 -
                          6 -
                          14 -
                          4;
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            if (hasAction && i == half) _action(context),
                            tab(i, room),
                          ],
                          if (hasAction && half >= items.length)
                            _action(context),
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

  Widget _action(BuildContext context) => CompositedTransformTarget(
    link: _anchor,
    child: OverlayPortal(
      controller: _fan,
      overlayChildBuilder: _fanOverlay,
      child: AnimatedBuilder(
        animation: _fanMotion,
        builder: (context, _) => NewMovementButton(
          onPressed: _pressCreate,
          open: widget.creating || (_fan.isShowing && _fanMotion.value > .02),
          waiting: widget.waiting,
          fan: _fan.isShowing,
        ),
      ),
    ),
  );

  /// El velo y los tres atajos, encima de todo, saliendo del «+».
  Widget _fanOverlay(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final incomeSoft = Color.alphaBlend(
      colors.income.withValues(alpha: .16),
      scheme.surfaceContainerLowest,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeFan();
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeFan,
              child: FadeTransition(
                opacity: _fanMotion,
                child: ColoredBox(
                  color: PistoTokens.brandInk.withValues(alpha: .18),
                ),
              ),
            ),
          ),
          for (final (index, (kind, label, icon, offset)) in _shortcuts.indexed)
            CompositedTransformFollower(
              link: _anchor,
              targetAnchor: Alignment.center,
              followerAnchor: Alignment.center,
              child: AnimatedBuilder(
                animation: _fanMotion,
                builder: (context, child) {
                  final start = index * .12;
                  final t = PistoMotion.spring.transform(
                    ((_fanMotion.value - start) / (1 - start)).clamp(0.0, 1.0),
                  );
                  return Transform.translate(
                    offset: offset * t,
                    child: Opacity(
                      opacity: _fanMotion.value.clamp(0.0, 1.0),
                      child: Transform.scale(scale: .5 + .5 * t, child: child),
                    ),
                  );
                },
                child: FractionalTranslation(
                  // El círculo queda centrado en su sitio; el nombre, debajo.
                  translation: const Offset(0, .16),
                  child: Semantics(
                    button: true,
                    label: label,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: newMovementShortcutKey(kind),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _pick(kind),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: kind == 'income'
                                  ? incomeSoft
                                  : scheme.surfaceContainerLowest,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: PistoTokens.brandInk.withValues(
                                    alpha: .18,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Icon(
                              icon,
                              size: 22,
                              color: kind == 'income'
                                  ? colors.income
                                  : scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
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
    this.fan = false,
  });
  final VoidCallback onPressed;
  final bool open;

  /// Los atajos están abiertos: el botón se vuelve de papel con la «×» en tinta.
  final bool fan;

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
                : widget.fan
                ? 'Cerrar'
                : 'Registrar movimiento',
            onPressed: _press,
            style: IconButton.styleFrom(
              backgroundColor: widget.waiting
                  ? Color.lerp(
                      _BarColors(scheme).bar,
                      _BarColors(scheme).idle,
                      .3,
                    )
                  : widget.fan
                  ? _BarColors(scheme).pill
                  : scheme.primary,
              foregroundColor: widget.waiting
                  ? _BarColors(scheme).idle
                  : widget.fan
                  ? _BarColors(scheme).selected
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
    this.labelRoom = 120,
  });

  /// El ancho que queda para el nombre de la pestaña activa.
  final double labelRoom;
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
    final duration = motionDuration(context, PistoMotion.springDuration);
    // Con la letra muy grande el nombre no cabe en la barra: solo el icono.
    final named =
        widget.selected &&
        MediaQuery.textScalerOf(context).scale(13) <= 17 &&
        widget.labelRoom >= 44;
    final glyph = ScaleTransition(
      scale: _popScale,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: motionDuration(context, PistoMotion.standard),
        builder: (context, value, _) => item.glyph == null
            ? Icon(
                widget.selected ? item.selectedIcon : item.icon,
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
    );
    final content = Padding(
      padding: EdgeInsets.fromLTRB(11, 0, named ? 14 : 11, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          glyph,
          if (named) ...[
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.labelRoom),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  fontSize: 13,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: colors.selected,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return Tooltip(
      message: item.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: item.label,
        hint: widget.waiting ? 'Disponible cuando responda el servidor' : null,
        excludeSemantics: true,
        child: AnimatedOpacity(
          opacity: widget.waiting ? .38 : 1,
          duration: motionDuration(context, PistoMotion.standard),
          child: AnimatedScale(
            scale: _pressed ? .9 : 1,
            duration: motionDuration(context, PistoMotion.fast),
            curve: PistoMotion.curve,
            // La pestaña activa es una píldora de papel con su nombre; al
            // cambiar, crece en la nueva y se recoge en la anterior.
            child: AnimatedContainer(
              duration: duration,
              curve: PistoMotion.spring,
              height: _tabHeight,
              constraints: const BoxConstraints(minWidth: _tabHeight),
              decoration: BoxDecoration(
                color: widget.selected
                    ? colors.pill
                    : colors.pill.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(_tabHeight / 2),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: _tap,
                  customBorder: const StadiumBorder(),
                  onHighlightChanged: (pressed) =>
                      setState(() => _pressed = pressed),
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused)
                        ? scheme.onSurface.withValues(alpha: .08)
                        : Colors.transparent,
                  ),
                  // Sin animaciones, sin AnimatedSize: con duración cero se
                  // vuelve a marcar en su propio layout y falla al cambiar.
                  child: reduceMotion(context)
                      ? content
                      : AnimatedSize(
                          duration: duration,
                          curve: PistoMotion.spring,
                          child: content,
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
