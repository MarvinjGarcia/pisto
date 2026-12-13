import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../mascot/mascot.dart';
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

/// Colores de la barra: blanca como las tarjetas sobre el papel (en oscuro, un
/// tono más claro que el fondo), con un filo fino; la pestaña activa en tinta
/// y rellena, las demás en línea y apagadas.
class _BarColors {
  _BarColors(ColorScheme scheme)
    : dark = scheme.brightness == Brightness.dark,
      bar = scheme.brightness == Brightness.dark
          ? scheme.surfaceContainerHigh
          : scheme.surfaceContainerLowest,
      line = scheme.outlineVariant,
      selected = scheme.onSurface,
      idle = scheme.onSurfaceVariant.withValues(alpha: .78),
      label = scheme.onSurface;
  final bool dark;
  final Color bar, line, selected, idle, label;

  /// Lo que se recorta dentro de un icono relleno: el color de la barra.
  Color get pill => bar;
}

const double newMovementButtonSize = 52;

/// El aro de papel alrededor del «+»: lo separa de la barra, como recortado.
const double _ringWidth = 5;

/// Aire sobre la barra para el «+», que sobresale por arriba.
const double _barTop = 26;
const double _barBottom = 16;
const double _barSide = 20;
const double _islandHeight = 62;
const double _islandRadius = 31;
const double _islandPadding = 9;

/// El punto bajo el icono de la pestaña activa.
const double _dotSize = 5;
const double _fadeHeight = 24;

/// Lo que la píldora de espera sobresale por encima de la barra (por encima
/// también del «+»).
const double _waitingLift = _fadeHeight + 18;

/// Los atajos del «+»: el tipo de movimiento, su nombre, su icono y dónde
/// quedan respecto al centro del botón (en abanico, el del medio más alto).
const _shortcuts = [
  ('expense', 'Gasto', LucideIcons.arrowDown, Offset(-96, -81)),
  ('transfer', 'Transferir', LucideIcons.arrowLeftRight, Offset(0, -117)),
  ('income', 'Ingreso', LucideIcons.arrowUp, Offset(96, -81)),
];

ValueKey<String> newMovementShortcutKey(String kind) =>
    ValueKey<String>('new-movement-$kind');

/// Una barra blanca que flota abajo, solo con iconos (el nombre de cada
/// pestaña lo dicen el lector de pantalla y el tooltip). La activa va rellena en
/// tinta con un punto debajo, que se desliza con el resorte de la app al cambiar
/// de pestaña. En medio sobresale el «+», en un aro de papel: con
/// [onCreateKind] abre tres atajos en abanico (gasto, transferencia, ingreso) y
/// gira hasta ser una «×».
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

  /// Abre los juegos desde la píldora de espera. Con él la barra crece lo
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

  /// En oscuro, sin sombra: sobre un fondo casi negro solo se vería como una
  /// mancha; la barra se separa por su tono y su filo.
  List<BoxShadow> _shadows(bool dark) => dark
      ? const []
      : [
          BoxShadow(
            color: PistoTokens.brandInk.withValues(alpha: .13),
            blurRadius: 26,
            offset: const Offset(0, 10),
            spreadRadius: -4,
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
    Widget tab(int i) => _NavButton(
      item: items[i],
      selected: i == widget.index,
      waiting: widget.waiting && i != widget.index,
      onTap: () {
        _closeFan();
        widget.onSelected(i);
      },
    );
    final slots = items.length + (hasAction ? 1 : 0);
    final actionAt = half >= items.length ? items.length : half;
    const ring = newMovementButtonSize + _ringWidth * 2;
    return LayoutBuilder(
      builder: (context, box) {
        final inner = box.maxWidth - (_barSide + _islandPadding) * 2;
        final centerX =
            _barSide + _islandPadding + inner / slots * (actionAt + .5);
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
                    border: Border.all(color: _BarColors(scheme).line),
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
                      // Cada pestaña tiene su lugar fijo y el «+» queda quieto en
                      // medio: lo único que se mueve es la píldora de la activa.
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final slots = items.length + (hasAction ? 1 : 0);
                          final slot = constraints.maxWidth / slots;
                          final active = widget.index.clamp(
                            0,
                            items.length - 1,
                          );
                          final at = hasAction && active >= half
                              ? active + 1
                              : active;
                          final dotLeft = slot * at + (slot - _dotSize) / 2;
                          return Stack(
                            children: [
                              AnimatedPositioned(
                                duration: motionDuration(
                                  context,
                                  PistoMotion.springDuration,
                                ),
                                curve: PistoMotion.spring,
                                left: dotLeft,
                                width: _dotSize,
                                top: _islandHeight / 2 + 16,
                                height: _dotSize,
                                child: IgnorePointer(
                                  child: AnimatedOpacity(
                                    opacity: widget.waiting ? .38 : 1,
                                    duration: motionDuration(
                                      context,
                                      PistoMotion.standard,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: _BarColors(scheme).selected,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  for (var i = 0; i < items.length; i++) ...[
                                    // El sitio del «+», que se dibuja encima de
                                    // la barra (sobresale por arriba).
                                    if (hasAction && i == half)
                                      SizedBox(width: slot),
                                    SizedBox(width: slot, child: tab(i)),
                                  ],
                                  if (hasAction && half >= items.length)
                                    SizedBox(width: slot),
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
            if (hasAction)
              // El «+» sobresale de la barra: su centro, un poco por debajo del
              // filo de arriba.
              Positioned(
                left: centerX - ring / 2,
                top: _barTop + 6 - ring / 2,
                child: _action(context),
              ),
          ],
        );
      },
    );
  }

  Widget _action(BuildContext context) => CompositedTransformTarget(
    link: _anchor,
    child: OverlayPortal(
      controller: _fan,
      overlayChildBuilder: _fanOverlay,
      child: Container(
        padding: const EdgeInsets.all(_ringWidth),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          shape: BoxShape.circle,
          boxShadow: widget.waiting
              ? null
              : [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: .35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                    spreadRadius: -6,
                  ),
                ],
        ),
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
    ),
  );

  /// El velo y los tres atajos, encima de todo, saliendo del «+».
  Widget _fanOverlay(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final dark = scheme.brightness == Brightness.dark;
    // Cada atajo con su color lleno: se distinguen de un vistazo, también
    // sobre el fondo oscuro.
    Color fill(String kind) => switch (kind) {
      'income' => colors.income,
      'expense' => colors.negative,
      _ => dark ? scheme.onSurface : PistoTokens.brandInk,
    };
    Color ink(String kind) => kind == 'transfer'
        ? (dark ? scheme.surface : Colors.white)
        : Colors.white;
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
                // Un velo fuerte que aparta la pantalla de los atajos.
                child: ColoredBox(
                  color: dark
                      ? Colors.black.withValues(alpha: .62)
                      : scheme.surface.withValues(alpha: .86),
                ),
              ),
            ),
          ),
          // La «×» encima del velo, en el sitio del «+»: siempre se ve.
          CompositedTransformFollower(
            link: _anchor,
            targetAnchor: Alignment.center,
            followerAnchor: Alignment.center,
            child: Semantics(
              button: true,
              label: 'Cerrar',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: _closeFan,
                child: AnimatedBuilder(
                  animation: _fanMotion,
                  builder: (context, child) => Transform.rotate(
                    angle: (1 - _fanMotion.value) * -.8,
                    child: Opacity(
                      opacity: _fanMotion.value.clamp(0.0, 1.0),
                      child: child,
                    ),
                  ),
                  child: Container(
                    width: newMovementButtonSize,
                    height: newMovementButtonSize,
                    decoration: BoxDecoration(
                      color: dark ? scheme.onSurface : PistoTokens.brandInk,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.x,
                      size: 24,
                      color: dark ? scheme.surface : Colors.white,
                    ),
                  ),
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
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: fill(kind),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: dark
                                    ? Colors.white.withValues(alpha: .18)
                                    : Colors.white,
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: fill(kind).withValues(alpha: .38),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Icon(icon, size: 24, color: ink(kind)),
                          ),
                          const SizedBox(height: 6),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Text(
                                label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                              ),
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
    final label = theme.textTheme.labelLarge;
    final status = Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // La mascota bosteza mientras despierta; sin mascota, el cargador.
          if (MascotStore.instance.kind != null)
            const PistoMascot(pose: MascotPose.yawn, size: 34)
          else
            SizedBox.square(
              dimension: 14,
              child: PistoLoader(
                size: 14,
                color: colors.label,
                label: 'Esperando al servidor',
              ),
            ),
          const SizedBox(width: 6),
          Text(
            'Despertando el servidor…',
            style: label?.copyWith(
              color: colors.label,
              fontWeight: FontWeight.w800,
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
        padding: EdgeInsets.fromLTRB(6, 3, play == null ? 14 : 4, 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            status,
            if (play != null) ...[
              const SizedBox(width: 6),
              Semantics(
                button: true,
                label: 'Jugar mientras despierta',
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
                      padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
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
                  ? scheme.surfaceContainerHighest
                  : widget.fan
                  ? scheme.onSurface
                  : scheme.primary,
              foregroundColor: widget.waiting
                  ? _BarColors(scheme).idle
                  : widget.fan
                  ? scheme.surface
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
    final glyph = ScaleTransition(
      scale: _popScale,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: motionDuration(context, PistoMotion.standard),
        builder: (context, value, _) => item.glyph == null
            ? Icon(
                widget.selected ? item.selectedIcon : item.icon,
                color: value,
                size: 24,
              )
            : CustomPaint(
                size: const Size.square(24),
                painter: _GlyphPainter(
                  item.glyph!,
                  value ?? color,
                  filled: widget.selected,
                  hole: colors.pill,
                ),
              ),
      ),
    );
    final content = Center(child: glyph);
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
            child: SizedBox(
              height: _islandHeight,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: _tap,
                  customBorder: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  onHighlightChanged: (pressed) =>
                      setState(() => _pressed = pressed),
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused)
                        ? scheme.onSurface.withValues(alpha: .08)
                        : Colors.transparent,
                  ),
                  child: content,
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
