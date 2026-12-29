import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'motion.dart';

/// Cuánto asoma la hoja de más arriba, de 0 (ninguna) a 1 (abierta del todo):
/// lo que queda detrás se aleja con ella (ver [SheetBackdrop]).
abstract final class SheetDepth {
  static final value = ValueNotifier<double>(0);
  static final _open = <Object, double>{};

  static void _report(Object sheet, double depth) {
    _open[sheet] = depth;
    _publish();
  }

  static void _forget(Object sheet) {
    final gone = _open.remove(sheet);
    if (gone == null || gone == 0) return;
    // Una hoja quitada de golpe, a medio árbol: se avisa al acabar el cuadro.
    SchedulerBinding.instance.addPostFrameCallback((_) => _publish());
  }

  static void _publish() {
    var depth = 0.0;
    for (final open in _open.values) {
      if (open > depth) depth = open;
    }
    value.value = depth;
  }
}

/// Las hojas de la app: suben frenando con suavidad mientras lo de detrás se
/// aleja, y bajan deprisa. Es `showModalBottomSheet` con ese movimiento; con
/// «reducir animaciones» aparecen sin movimiento.
Future<T?> showPistoSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool? showDragHandle,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  Clip? clipBehavior,
  ShapeBorder? shape,
  Color? backgroundColor,
  Color? barrierColor,
  BoxConstraints? constraints,
  RouteSettings? routeSettings,

  /// Para la hoja que trae su propio movimiento; si no, el de la app.
  AnimationStyle? sheetAnimationStyle,
}) {
  final still = reduceMotion(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useRootNavigator: useRootNavigator,
    clipBehavior: clipBehavior,
    shape: shape,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor,
    constraints: constraints,
    routeSettings: routeSettings,
    sheetAnimationStyle: still
        ? AnimationStyle.noAnimation
        : sheetAnimationStyle ??
              const AnimationStyle(
                duration: Duration(milliseconds: 500),
                reverseDuration: Duration(milliseconds: 300),
                // Arranca suave y frena largo: se la ve subir entera.
                curve: PistoMotion.travel,
                reverseCurve: Curves.easeIn,
              ),
    builder: (context) => _SheetScope(child: Builder(builder: builder)),
  );
}

/// Cuenta a [SheetDepth] cuánto asoma su hoja.
class _SheetScope extends StatefulWidget {
  const _SheetScope({required this.child});
  final Widget child;

  @override
  State<_SheetScope> createState() => _SheetScopeState();
}

class _SheetScopeState extends State<_SheetScope> {
  Animation<double>? _animation;

  void _tell() => SheetDepth._report(this, _animation?.value ?? 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (animation == _animation) return;
    _animation?.removeListener(_tell);
    _animation = animation?..addListener(_tell);
  }

  @override
  void dispose() {
    _animation?.removeListener(_tell);
    SheetDepth._forget(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Lo que queda detrás de una hoja: mientras la hoja sube, se aleja un poco y
/// redondea sus esquinas, y vuelve cuando la hoja baja. Va alrededor de cada
/// pantalla entera. Con «reducir animaciones» no se mueve.
class SheetBackdrop extends StatelessWidget {
  const SheetBackdrop({super.key, required this.child});
  final Widget child;

  /// Cuánto se achica la app detrás de una hoja abierta del todo.
  static const recede = .08;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return ValueListenableBuilder<double>(
      valueListenable: SheetDepth.value,
      child: child,
      builder: (context, depth, child) {
        // Siempre la misma forma: la pantalla no se reconstruye al abrir una hoja.
        final t = still ? 0.0 : Curves.easeInOutCubic.transform(depth);
        return Transform.scale(
          scale: 1 - SheetBackdrop.recede * t,
          alignment: const Alignment(0, -.1),
          child: ClipRRect(
            clipBehavior: t == 0 ? Clip.none : Clip.antiAlias,
            borderRadius: BorderRadius.circular(34 * t),
            child: child,
          ),
        );
      },
    );
  }
}
