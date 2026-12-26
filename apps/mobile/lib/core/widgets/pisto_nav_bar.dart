import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import '../mascot/mascot.dart';
import '../motion/haptics.dart';
import '../motion/motion.dart';
import '../theme/tokens.g.dart';
import 'pisto_loader.dart';
import 'waking.dart';

/// Una sección de la app en la barra: su nombre y su dibujo.
class NavItem {
  const NavItem({required this.label, required this.glyph});
  final String label;
  final NavGlyph glyph;
}

/// Los dibujos de las secciones: en línea cuando están apagadas y rellenos en la
/// que se ve.
enum NavGlyph { wallet, movements, statistics, more }

/// La isla: 70 de alto, a 12 de los lados y a 18 del borde de abajo (o justo
/// encima de la barra de gestos del teléfono).
const double navIslandHeight = 70;
const double _islandRadius = 30;
const double _islandPadding = 6;
const double _islandMaxWidth = 460;
const double _barSide = 12;
const double _barBottom = 18;

/// Encogida, al bajar por una lista. Con menos ancho, los importes de las filas
/// asomarían cortados junto a sus esquinas.
const double _compactScale = .94;

/// Cuánto tapa la barra lo que pasa por detrás (1 es sólida) y cuánto lo
/// difumina, para que no ensucie los nombres.
const double _barOpacity = .7;
const double _barBlur = 9;

/// Lo que pesa cada opción en el ancho: las de las orillas llevan nombres cortos
/// y las de dentro, largos; así todos respiran parecido. Suman los 354 con que
/// se dibujó la barra (un teléfono de 390).
const int _edgeShare = 63, _innerShare = 82, _createShare = 64;
const double _designWidth = 354;
const double _labelSize = 11.5;

/// Lo que ocupa la píldora de espera, encima de la isla.
const double _waitingLift = 50;

const navIslandKey = ValueKey<String>('nav-island');

/// El aire al final de una lista que pasa por detrás de la barra: lo que la
/// barra tapa más un respiro, para que la última fila se lea entera.
double navBarClearance(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 24;

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// El color de una cuenta, listo para escribir con él sobre la barra ([bar]): se
/// oscurece (o se aclara, en oscuro) hasta que se lee. Una cuenta gris no tiene
/// color que prestar y deja la tinta ([ink]).
Color navTone(Color account, {required Color bar, required Color ink}) {
  var tone = HSLColor.fromColor(account);
  if (tone.saturation < .18) return ink;
  final dark = ink.computeLuminance() > bar.computeLuminance();
  // Un azul aclarado tira a lila: se corre un poco hacia el celeste.
  if (dark && tone.hue > 210 && tone.hue < 255) {
    tone = tone
        .withHue(tone.hue - 10)
        .withSaturation(math.min(1, tone.saturation * 1.4));
  }
  while (_contrast(tone.toColor(), bar) < 5.2 &&
      (dark ? tone.lightness < 1 : tone.lightness > 0)) {
    tone = tone.withLightness(
      (tone.lightness + (dark ? .02 : -.02)).clamp(0.0, 1.0),
    );
  }
  return tone.toColor();
}

/// Los colores de la barra salen del tema: su arena es la línea del papel, y
/// cada tema tiene la suya.
class _BarColors {
  _BarColors(ColorScheme scheme)
    : dark = scheme.brightness == Brightness.dark,
      ink = scheme.onSurface,
      bar = scheme.outlineVariant.withValues(alpha: _barOpacity),
      seen = Color.alphaBlend(
        scheme.outlineVariant.withValues(alpha: _barOpacity),
        scheme.surface,
      ),
      idle = Color.lerp(
        scheme.onSurfaceVariant,
        scheme.onSurface,
        scheme.brightness == Brightness.dark ? .5 : .6,
      )!;
  final bool dark;

  /// [seen] es la barra tal como se ve sobre el papel; [idle], las opciones
  /// apagadas.
  final Color ink, bar, seen, idle;

  Color get edge => ink.withValues(alpha: dark ? .1 : .13);
  Color get light => Colors.white.withValues(alpha: dark ? .07 : .4);
}

/// La barra de abajo: una isla que flota sobre el contenido y lo deja intuir por
/// detrás. Siempre las mismas opciones, con su nombre, y el «+» en el centro
/// exacto, como una más. La que se ve va rellena y con el color de la cuenta que
/// está delante en la billetera ([account]); las demás, en línea.
///
/// Va con `Scaffold.extendBody`: cada pantalla deja al final el aire de
/// [navBarClearance].
class PistoNavBar extends StatelessWidget {
  const PistoNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.onCreate,
    this.account,
    this.compact = false,
    this.creating = false,
    this.waiting = false,
    this.pending,
    this.pendingCreate = false,
    this.note,
    this.notePose = MascotPose.sleep,
    this.onPlay,
    this.onDrop,
  }) : assert(items.length > 0);
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelected;

  /// Sin él no hay «+» (quien solo puede leer).
  final VoidCallback? onCreate;

  /// El color de la cuenta de delante; sin él, la activa va en tinta.
  final Color? account;

  /// Se bajó por la lista: la isla se encoge para dejar leer.
  final bool compact;

  /// La hoja de nuevo movimiento está abierta: el «+» se vuelve «×».
  final bool creating;

  /// El servidor aún no contesta: las demás opciones se ven apagadas. Siguen
  /// recibiendo el toque: lo que se toca queda pedido ([pending]).
  final bool waiting;

  /// La sección que se pidió abrir mientras se espera: queda encendida y late
  /// hasta que se abre. [pendingCreate]: lo pedido es registrar.
  final int? pending;
  final bool pendingCreate;

  /// Lo que dice la píldora sobre la barra; sin él no hay píldora (en Inicio lo
  /// cuenta la tarjeta de espera). [notePose] es lo que hace la mascota en ella.
  final String? note;
  final MascotPose notePose;

  /// Desde la píldora: abre los juegos o, si hay algo pedido, deja de esperarlo.
  final VoidCallback? onPlay, onDrop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = _BarColors(theme.colorScheme);
    final paper = theme.scaffoldBackgroundColor;
    final bottom = math.max(
      _barBottom,
      MediaQuery.paddingOf(context).bottom + 6,
    );
    final note = waiting ? this.note : null;
    final settle = motionDuration(context, PistoMotion.springDuration);
    // Desde la mitad de la isla hasta su filo de abajo.
    const fade = 46.0;
    return SizedBox(
      // Con la píldora la barra crece: fuera de sus límites no llega el toque.
      height: (note == null ? 0 : _waitingLift) + navIslandHeight + bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Lo que pasa por detrás se apaga antes del borde de la pantalla: nada
          // asoma cortado por debajo de la isla.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: bottom + fade,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [paper.withValues(alpha: 0), paper],
                    stops: [0, fade / (bottom + fade)],
                  ),
                ),
              ),
            ),
          ),
          // Un toque que falla por poco no abre la fila que hay detrás.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: bottom + navIslandHeight,
            child: const AbsorbPointer(),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottom,
            height: navIslandHeight,
            child: SafeArea(
              top: false,
              bottom: false,
              minimum: const EdgeInsets.symmetric(horizontal: _barSide),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _islandMaxWidth),
                  child: AnimatedSlide(
                    offset: Offset(0, compact ? 5 / navIslandHeight : 0),
                    duration: settle,
                    curve: PistoMotion.spring,
                    child: AnimatedScale(
                      scale: compact ? _compactScale : 1,
                      alignment: Alignment.bottomCenter,
                      duration: settle,
                      curve: PistoMotion.spring,
                      child: _island(context, colors),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: _barSide,
            right: _barSide,
            bottom: bottom + navIslandHeight + 8,
            child: Center(
              child: AnimatedSwitcher(
                duration: motionDuration(context, PistoMotion.standard),
                child: note == null
                    ? const SizedBox.shrink()
                    : _WaitingPill(
                        key: const ValueKey('waiting'),
                        text: note,
                        pose: notePose,
                        onPlay: onPlay,
                        onDrop: onDrop,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _island(BuildContext context, _BarColors colors) => CustomPaint(
    // En oscuro, sin sombra: sobre un fondo casi negro solo se vería como una
    // mancha; la isla se separa por su tono y su filo.
    painter: colors.dark ? null : const NavShadowPainter(),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(_islandRadius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: _barBlur, sigmaY: _barBlur),
        child: CustomPaint(
          key: navIslandKey,
          painter: _SurfacePainter(colors),
          child: Material(
            type: MaterialType.transparency,
            child: SizedBox(
              width: double.infinity,
              height: navIslandHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _islandPadding),
                child: LayoutBuilder(
                  builder: (context, box) => _options(
                    context,
                    colors,
                    // En un teléfono angosto los nombres se achican todos por
                    // igual, y en uno ancho crecen un poco.
                    (_labelSize * box.maxWidth / _designWidth).clamp(10.3, 12),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _options(BuildContext context, _BarColors colors, double labelSize) {
    final create = onCreate;
    final tone = account == null
        ? colors.ink
        : navTone(account!, bar: colors.seen, ink: colors.ink);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: labelSize, height: 1.3, letterSpacing: 0),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: tone),
          duration: motionDuration(context, PistoMotion.standard),
          builder: (context, active, _) {
            Widget group(int from, int to) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = from; i < to; i++)
                  Expanded(
                    flex: i == 0 || i == items.length - 1
                        ? _edgeShare
                        : _innerShare,
                    child: _section(i, colors.idle, active ?? tone),
                  ),
              ],
            );
            if (create == null) return group(0, items.length);
            // Los dos lados miden lo mismo: el «+» queda en el centro exacto.
            final half = (items.length + 1) ~/ 2;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: _edgeShare + _innerShare, child: group(0, half)),
                Expanded(
                  flex: _createShare,
                  child: NewMovementButton(
                    onPressed: create,
                    open: creating,
                    waiting: waiting,
                    pending: waiting && pendingCreate,
                  ),
                ),
                Expanded(
                  flex: _edgeShare + _innerShare,
                  child: group(half, items.length),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _section(int i, Color idle, Color active) {
    final item = items[i], selected = i == index;
    return _BarOption(
      label: item.label,
      name: item.label,
      selected: selected,
      waiting: waiting && !selected,
      pending: waiting && i == pending,
      color: selected ? active : idle,
      onTap: () => onSelected(i),
      icon: NavGlyphIcon(
        glyph: item.glyph,
        selected: selected,
        idle: idle,
        active: active,
      ),
    );
  }
}

/// La sombra de la isla, solo por fuera: la barra deja ver lo de detrás, y una
/// sombra debajo de ella la ensuciaría.
class NavShadowPainter extends CustomPainter {
  const NavShadowPainter();

  static const _shadows = [
    (drop: 14.0, spread: -10.0, blur: 13.0),
    (drop: 3.0, spread: -4.0, blur: 4.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final island = RRect.fromRectAndRadius(
      area,
      const Radius.circular(_islandRadius),
    );
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(area.inflate(60))
          ..addRRect(island),
      );
    for (final shadow in _shadows) {
      canvas.drawRRect(
        island.shift(Offset(0, shadow.drop)).inflate(shadow.spread),
        Paint()
          ..color = PistoTokens.brandInk.withValues(alpha: .24)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow.blur),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(NavShadowPainter old) => false;
}

/// El fondo de la isla: su arena, un filo fino y una luz arriba, como si tuviera
/// grosor.
class _SurfacePainter extends CustomPainter {
  _SurfacePainter(_BarColors colors)
    : bar = colors.bar,
      edge = colors.edge,
      light = colors.light;
  final Color bar, edge, light;

  @override
  void paint(Canvas canvas, Size size) {
    final island = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(_islandRadius),
    );
    canvas
      ..drawRRect(island, Paint()..color = bar)
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRRect(island),
          Path()..addRRect(island.shift(const Offset(0, 1.5))),
        ),
        Paint()..color = light,
      )
      ..drawDRRect(island, island.deflate(1), Paint()..color = edge);
  }

  @override
  bool shouldRepaint(_SurfacePainter old) =>
      old.bar != bar || old.edge != edge || old.light != light;
}

/// La espera, sobre la barra, donde no se ve la tarjeta de Inicio: la mascota
/// duerme echada en la píldora. Al lado, «Jugar»; o, si hay algo pedido, la ×
/// para dejar de esperarlo.
class _WaitingPill extends StatelessWidget {
  const _WaitingPill({
    super.key,
    required this.text,
    required this.pose,
    this.onPlay,
    this.onDrop,
  });
  final String text;
  final MascotPose pose;
  final VoidCallback? onPlay, onDrop;

  static const _height = 42.0, _mascot = 54.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = _BarColors(scheme);
    final play = onPlay, drop = onDrop;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: ListenableBuilder(
        listenable: MascotStore.instance,
        builder: (context, _) {
          final mascot = MascotStore.instance.kind != null;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                // En oscuro no hay sombra: se despega de las tarjetas que tapa
                // con el tono y el filo de la barra.
                color: colors.dark
                    ? colors.seen
                    : scheme.surfaceContainerLowest,
                shape: StadiumBorder(
                  side: colors.dark
                      ? BorderSide(color: colors.edge)
                      : BorderSide.none,
                ),
                elevation: colors.dark ? 0 : 4,
                shadowColor: PistoTokens.brandInk.withValues(alpha: .4),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: _height),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (mascot)
                        const SizedBox(width: _mascot + 12)
                      else
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
                          child: PistoLoader(
                            size: 14,
                            color: colors.ink,
                            label: 'Esperando al servidor',
                          ),
                        ),
                      Flexible(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.ink,
                              fontSize: 13.5,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ),
                      if (drop != null)
                        DropQueued(onPressed: drop)
                      else if (play != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
                          child: SizedBox(
                            // El botón guarda 48 para el dedo; la píldora, no.
                            height: _height,
                            child: OverflowBox(
                              fit: OverflowBoxFit.deferToChild,
                              maxHeight: 48,
                              child: PlayWhileWaiting(onPressed: play),
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 18),
                    ],
                  ),
                ),
              ),
              if (mascot)
                Positioned(
                  left: 8,
                  bottom: 3,
                  child: IgnorePointer(
                    child: PistoMascot(pose: pose, size: _mascot, loop: true),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// El «+» de la barra: una moneda del color de acción, del tamaño de los demás
/// dibujos y con su nombre debajo. Mientras la hoja de nuevo movimiento está
/// abierta ([open]) gira hasta ser una «×».
class NewMovementButton extends StatelessWidget {
  const NewMovementButton({
    super.key,
    required this.onPressed,
    this.open = false,
    this.waiting = false,
    this.pending = false,
  });
  final VoidCallback onPressed;
  final bool open;

  /// Aún no se puede registrar: se ve apagado, sin el color de acción.
  /// [pending]: ya se pidió y se abre al despertar; vuelve a encenderse y late.
  final bool waiting, pending;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = _BarColors(scheme);
    final off = waiting && !pending;
    return _BarOption(
      label: 'Registrar',
      name: 'Registrar movimiento',
      color: colors.idle,
      waiting: waiting,
      pending: pending,
      onTap: onPressed,
      icon: AnimatedRotation(
        turns: open ? .125 : 0,
        duration: motionDuration(context, PistoMotion.springDuration),
        curve: PistoMotion.spring,
        child: CustomPaint(
          painter: _CoinPainter(
            fill: off ? colors.idle : scheme.primary,
            ink: off ? colors.seen : scheme.onPrimary,
          ),
        ),
      ),
    );
  }
}

/// Una opción de la barra: el dibujo arriba y el nombre debajo. Todo su hueco
/// recibe el toque.
class _BarOption extends StatefulWidget {
  const _BarOption({
    required this.label,
    required this.name,
    required this.color,
    required this.icon,
    required this.onTap,
    this.selected,
    this.waiting = false,
    this.pending = false,
  });

  /// [label] es lo que se lee; [name], lo que dicen el lector de pantalla y la
  /// pulsación larga.
  final String label, name;
  final Color color;
  final Widget icon;
  final VoidCallback onTap;

  /// Si es la sección que se ve. El «+» no es una sección: nulo.
  final bool? selected;

  /// Se abre cuando conteste el servidor: se ve apagada. Si ya se pidió
  /// ([pending]), late hasta abrirse.
  final bool waiting, pending;

  @override
  State<_BarOption> createState() => _BarOptionState();
}

class _BarOptionState extends State<_BarOption> {
  bool _pressed = false;

  void _tap() {
    // Un toque sobre la sección que ya se ve solo refresca: sin vibración.
    if (widget.selected != true) Haptics.selection();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final standard = motionDuration(context, PistoMotion.standard);
    return Tooltip(
      message: widget.name,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.name,
        hint: widget.pending
            ? 'Se abre cuando Pisto despierte. Toca otra vez para cancelar'
            : widget.waiting
            ? 'Se abrirá cuando Pisto despierte'
            : null,
        onTap: _tap,
        excludeSemantics: true,
        child: InkWell(
          onTap: _tap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_islandRadius - 8),
          ),
          onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? scheme.onSurface.withValues(alpha: .08)
                : Colors.transparent,
          ),
          child: AnimatedOpacity(
            opacity: widget.waiting && !widget.pending ? .38 : 1,
            duration: standard,
            child: _Beat(
              active: widget.pending,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: _pressed ? .86 : 1,
                    duration: motionDuration(context, PistoMotion.fast),
                    curve: PistoMotion.curve,
                    child: SizedBox.square(dimension: 24, child: widget.icon),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AnimatedDefaultTextStyle(
                        duration: standard,
                        style: DefaultTextStyle.of(context).style.copyWith(
                          color: widget.color,
                          fontWeight: widget.selected == true || widget.pending
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                        child: Text(widget.label, maxLines: 1, softWrap: false),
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

/// El latido de la opción pedida: se atenúa y vuelve mientras se espera. Con
/// «reducir animaciones» queda encendida, sin latir.
class _Beat extends StatefulWidget {
  const _Beat({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_Beat> createState() => _BeatState();
}

class _BeatState extends State<_Beat> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final _opacity = Tween<double>(
    begin: 1,
    end: .45,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  void _sync() {
    if (widget.active && !reduceMotion(context)) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Beat old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}

/// El dibujo de una sección. Al pasar a ella, el relleno crece desde dentro de
/// la línea con el resorte de la app.
class NavGlyphIcon extends StatelessWidget {
  const NavGlyphIcon({
    super.key,
    required this.glyph,
    required this.selected,
    required this.idle,
    required this.active,
  });
  final NavGlyph glyph;
  final bool selected;
  final Color idle, active;

  @override
  Widget build(BuildContext context) {
    final fade = motionDuration(context, PistoMotion.standard);
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedOpacity(
          opacity: selected ? 0 : 1,
          duration: fade,
          child: CustomPaint(painter: _LinePainter(glyph, idle)),
        ),
        AnimatedOpacity(
          opacity: selected ? 1 : 0,
          duration: fade,
          child: AnimatedScale(
            scale: selected ? 1.08 : .7,
            duration: motionDuration(context, PistoMotion.springDuration),
            curve: PistoMotion.spring,
            child: CustomPaint(painter: _SolidPainter(glyph, active)),
          ),
        ),
      ],
    );
  }
}

RRect _box(double x, double y, double width, double height, double radius) =>
    RRect.fromLTRBR(x, y, x + width, y + height, Radius.circular(radius));

/// Un recibo: esquinas suaves arriba y, abajo, el corte en zigzag.
Path _receipt(Rect box, double radius, double bite) {
  final path = Path()
    ..moveTo(box.left + radius, box.top)
    ..lineTo(box.right - radius, box.top)
    ..arcToPoint(
      Offset(box.right, box.top + radius),
      radius: Radius.circular(radius),
    )
    ..lineTo(box.right, box.bottom);
  for (var i = 1; i <= 6; i++) {
    path.lineTo(
      box.right - box.width / 6 * i,
      i.isOdd ? box.bottom - bite : box.bottom,
    );
  }
  return path
    ..lineTo(box.left, box.top + radius)
    ..arcToPoint(
      Offset(box.left + radius, box.top),
      radius: Radius.circular(radius),
    )
    ..close();
}

/// Los dibujos rellenos, sobre una cuadrícula de 24. Lo que llevan dentro (el
/// broche, los renglones) son huecos de verdad: se ve la barra.
class _SolidPainter extends CustomPainter {
  const _SolidPainter(this.glyph, this.color);
  final NavGlyph glyph;
  final Color color;

  Path get _shape {
    final path = Path()..fillType = PathFillType.evenOdd;
    switch (glyph) {
      case NavGlyph.wallet:
        path
          ..addRRect(
            RRect.fromLTRBAndCorners(
              4.6,
              3,
              19.4,
              6.3,
              topLeft: const Radius.circular(2.4),
              topRight: const Radius.circular(2.4),
            ),
          )
          ..addRRect(_box(2.4, 7.9, 19.2, 13.1, 3.4))
          ..addOval(
            Rect.fromCircle(center: const Offset(17, 14.45), radius: 1.75),
          );
      case NavGlyph.movements:
        path.addPath(
          _receipt(const Rect.fromLTRB(5, 2, 19, 22), 1.6, 1.75),
          Offset.zero,
        );
        for (final (y, width) in const [(6.4, 7.9), (10.2, 7.9), (14.0, 5.1)]) {
          path.addRRect(_box(8.05, y, width, 1.7, .85));
        }
      case NavGlyph.statistics:
        path
          ..addRRect(_box(3, 12, 4.8, 9, 1.7))
          ..addRRect(_box(9.6, 3.5, 4.8, 17.5, 1.7))
          ..addRRect(_box(16.2, 8.5, 4.8, 12.5, 1.7));
      case NavGlyph.more:
        for (final x in const [3.0, 13.2]) {
          for (final y in const [3.0, 13.2]) {
            path.addRRect(_box(x, y, 7.8, 7.8, 2.4));
          }
        }
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 24)
    ..drawPath(_shape, Paint()..color = color);

  @override
  bool shouldRepaint(_SolidPainter old) =>
      old.glyph != glyph || old.color != color;
}

/// Los mismos dibujos en línea, con la misma silueta.
class _LinePainter extends CustomPainter {
  const _LinePainter(this.glyph, this.color);
  final NavGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case NavGlyph.wallet:
        canvas
          ..drawPath(
            Path()
              ..moveTo(5.6, 5.5)
              ..arcToPoint(
                const Offset(7.3, 3.9),
                radius: const Radius.circular(1.7),
              )
              ..lineTo(16.7, 3.9)
              ..arcToPoint(
                const Offset(18.4, 5.5),
                radius: const Radius.circular(1.7),
              ),
            line,
          )
          ..drawRRect(_box(3.2, 8.6, 17.6, 11.5, 2.7), line)
          ..drawCircle(const Offset(16.8, 14.35), 1.45, Paint()..color = color);
      case NavGlyph.movements:
        canvas
          ..drawPath(
            _receipt(const Rect.fromLTRB(6, 2.95, 18, 20.4), 1.1, 1.45),
            line,
          )
          ..drawLine(const Offset(9.2, 7.5), const Offset(14.8, 7.5), line)
          ..drawLine(const Offset(9.2, 11.5), const Offset(14.8, 11.5), line);
      case NavGlyph.statistics:
        canvas
          ..drawRRect(_box(3.95, 12.9, 3, 7.2, 1.1), line)
          ..drawRRect(_box(10.5, 4.4, 3, 15.7, 1.1), line)
          ..drawRRect(_box(17.05, 9.4, 3, 10.7, 1.1), line);
      case NavGlyph.more:
        for (final x in const [3.95, 14.15]) {
          for (final y in const [3.95, 14.15]) {
            canvas.drawRRect(_box(x, y, 5.9, 5.9, 1.6), line);
          }
        }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.glyph != glyph || old.color != color;
}

/// La moneda del «+».
class _CoinPainter extends CustomPainter {
  const _CoinPainter({required this.fill, required this.ink});
  final Color fill, ink;

  @override
  void paint(Canvas canvas, Size size) {
    final cross = Paint()
      ..color = ink
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas
      ..scale(size.width / 24)
      ..drawCircle(const Offset(12, 12), 12.6, Paint()..color = fill)
      ..drawLine(const Offset(12, 6.8), const Offset(12, 17.2), cross)
      ..drawLine(const Offset(6.8, 12), const Offset(17.2, 12), cross);
  }

  @override
  bool shouldRepaint(_CoinPainter old) => old.fill != fill || old.ink != ink;
}
