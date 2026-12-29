import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../motion/sheets.dart';

/// Marca un subárbol cuyo título ya está en la barra superior (las pestañas
/// principales: «Movimientos», «Estadísticas», «Más»). Dentro de él,
/// `ScreenTitle` no se dibuja, para no decir lo mismo dos veces.
class ScreenTitleHost extends InheritedWidget {
  const ScreenTitleHost({super.key, required super.child});

  static bool hosts(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScreenTitleHost>() != null;

  @override
  bool updateShouldNotify(ScreenTitleHost oldWidget) => false;
}

/// Lo que una pantalla abierta con [PistoPage] le cuenta a su barra: el texto de
/// su `ScreenTitle`, para repetirlo en pequeño cuando el grande se va con el
/// desplazamiento.
class TitleBarScope extends InheritedWidget {
  const TitleBarScope({super.key, required this.title, required super.child});

  final ValueNotifier<String?> title;

  static TitleBarScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TitleBarScope>();

  @override
  bool updateShouldNotify(TitleBarScope oldWidget) => title != oldWidget.title;
}

/// ¿El contenido ya se desplazó lo bastante como para tratar la barra como
/// «recogida»? Solo cuentan los desplazamientos verticales (las filas de chips
/// horizontales no).
bool scrolledPast(ScrollNotification notification, double threshold) =>
    notification.metrics.axis == Axis.vertical &&
    notification.metrics.pixels > threshold;

/// La línea fina bajo la barra superior: aparece cuando hay contenido pasando
/// por debajo y desaparece arriba del todo, donde la barra y la página son un
/// mismo papel.
class TitleBarEdge extends StatelessWidget implements PreferredSizeWidget {
  const TitleBarEdge({super.key, required this.visible});
  final bool visible;

  @override
  Size get preferredSize => const Size.fromHeight(1);

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: visible ? 1 : 0,
    duration: motionDuration(context, PistoMotion.standard),
    curve: PistoMotion.curve,
    // Una línea pintada, no un `Divider`: no es un separador de contenido.
    child: ColoredBox(
      color: Theme.of(context).colorScheme.outlineVariant,
      child: const SizedBox(height: 1, width: double.infinity),
    ),
  );
}

/// El título pequeño de la barra: entra desde abajo con un resorte cuando el
/// título grande de la pantalla se va por arriba, y se retira al volver.
///
/// Lo oyen los lectores de pantalla solo a través del título grande (que sigue
/// en la página), así que este queda fuera de la semántica.
class CollapsedTitle extends StatelessWidget {
  const CollapsedTitle({super.key, required this.text, required this.visible});
  final String? text;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final value = text;
    // Arriba del todo no hay título pequeño: solo existe mientras se ve (y
    // mientras entra o sale).
    return ExcludeSemantics(
      child: AnimatedSwitcher(
        duration: motionDuration(context, PistoMotion.springDuration),
        reverseDuration: motionDuration(context, PistoMotion.fast),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerLeft,
          children: [...previous, ?current],
        ),
        // El resorte solo mueve el título (puede pasarse de 1); la opacidad va
        // con una curva que no se sale de 0–1.
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: const Interval(0, .4),
          ),
          child: SlideTransition(
            position: Tween(begin: const Offset(0, .5), end: Offset.zero)
                .animate(
                  CurvedAnimation(parent: animation, curve: PistoMotion.spring),
                ),
            child: child,
          ),
        ),
        child: visible && value != null
            ? Text(
                value,
                key: ValueKey(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              )
            : const SizedBox.shrink(key: ValueKey('none')),
      ),
    );
  }
}

/// Página abierta encima de las pestañas (Cuentas, Categorías, Mi perfil…).
///
/// Arriba del todo no hay barra: la flecha de volver va en la misma línea que el
/// título grande de la pantalla («← Cuentas … +»), sin una fila vacía encima. Al
/// desplazarse, baja una barra fina con la flecha y el título en pequeño, y una
/// línea debajo.
class PistoPage extends StatefulWidget {
  const PistoPage({super.key, required this.child});
  final Widget child;

  @override
  State<PistoPage> createState() => _PistoPageState();
}

class _PistoPageState extends State<PistoPage> {
  /// Hasta dónde hay que desplazar para que el título grande se haya ido.
  static const _threshold = 44.0;
  final _title = ValueNotifier<String?>(null);
  bool _scrolled = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final scrolled = scrolledPast(notification, _threshold);
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final paper = Theme.of(context).scaffoldBackgroundColor;
    // Si se abre una hoja encima, la página entera se aleja con ella.
    return SheetBackdrop(child: _page(paper));
  }

  Widget _page(Color paper) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: TitleBarScope(title: _title, child: widget.child),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_scrolled,
                child: AnimatedSlide(
                  offset: _scrolled ? Offset.zero : const Offset(0, -1),
                  duration: motionDuration(context, PistoMotion.standard),
                  curve: PistoMotion.curve,
                  child: AnimatedOpacity(
                    opacity: _scrolled ? 1 : 0,
                    duration: motionDuration(context, PistoMotion.fast),
                    child: ColoredBox(
                      color: paper,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 52,
                            child: Row(
                              children: [
                                const SizedBox(width: 4),
                                // Solo existe mientras se ve: arriba del todo la
                                // flecha es la de la línea del título.
                                if (_scrolled)
                                  const BackButton()
                                else
                                  const SizedBox(width: 48),
                                Expanded(
                                  child: ValueListenableBuilder<String?>(
                                    valueListenable: _title,
                                    builder: (context, title, _) =>
                                        CollapsedTitle(
                                          text: title,
                                          visible: _scrolled,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                              ],
                            ),
                          ),
                          const TitleBarEdge(visible: true),
                        ],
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
