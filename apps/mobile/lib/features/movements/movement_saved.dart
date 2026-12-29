import 'package:flutter/material.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import 'movement_repository.dart';

/// Lo que se guardó en la hoja de registrar, para el aviso de después.
class SavedMovement {
  const SavedMovement(this.text, {this.id});

  /// «Gasto de L 150.00 en Efectivo», «3 movimientos guardados».
  final String text;

  /// El movimiento, si fue uno solo: es lo que «Deshacer» anula.
  final String? id;
}

/// «1 movimiento guardado», «3 movimientos guardados».
String savedMovementsText(int count) =>
    count == 1 ? '1 movimiento guardado' : '$count movimientos guardados';

/// El aviso al guardar un movimiento: una palomita que se dibuja dentro de un
/// círculo verde y qué se guardó, con el monto y la cuenta («Gasto de L 150.00
/// en Efectivo»). Con [onUndo] ofrece «Deshacer» y dura un poco más.
SnackBar movementSavedSnackBar(String text, {VoidCallback? onUndo}) => SnackBar(
  content: Row(
    children: [
      const DrawnCheck(),
      const SizedBox(width: 12),
      Expanded(child: Text(text)),
    ],
  ),
  duration: Duration(seconds: onUndo == null ? 4 : 6),
  // Con un botón, Flutter lo dejaría puesto hasta que se tocara.
  persist: false,
  action: onUndo == null
      ? null
      : SnackBarAction(label: 'Deshacer', onPressed: onUndo),
);

/// Enseña el aviso de [saved]. «Deshacer» anula el movimiento (queda entre los
/// anulados, como al anularlo desde la lista) y avisa con [onUndone].
void showMovementSaved(
  BuildContext context,
  SavedMovement saved, {
  required MovementRepository repository,
  required String workspaceId,
  VoidCallback? onUndone,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final id = saved.id;
  Future<void> undo() async {
    String text;
    try {
      await repository.cancelMovement(workspaceId, id!);
      Haptics.cancelled();
      text = 'Movimiento anulado';
    } catch (_) {
      text = 'No pudimos deshacerlo. Revisa la lista antes de reintentar.';
    }
    if (messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
    // Siempre: aunque no llegara la respuesta, pudo haberse anulado.
    onUndone?.call();
  }

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      movementSavedSnackBar(saved.text, onUndo: id == null ? null : undo),
    );
}

/// Una palomita que se traza de un lado al otro mientras su círculo aparece
/// con un pequeño rebote. Con «reducir animaciones», ya dibujada.
class DrawnCheck extends StatefulWidget {
  const DrawnCheck({super.key, this.size = 28});
  final double size;

  @override
  State<DrawnCheck> createState() => _DrawnCheckState();
}

class _DrawnCheckState extends State<DrawnCheck>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else if (_controller.value == 0 && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final green = PistoColors.of(context).income;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final pop = PistoMotion.spring.transform(
            const Interval(0, .55).transform(t),
          );
          final stroke = Curves.easeOutCubic.transform(
            const Interval(.3, 1).transform(t),
          );
          return Transform.scale(
            scale: .4 + .6 * pop,
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _CheckPainter(stroke, green),
            ),
          );
        },
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.progress, this.color);
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawCircle(size.center(Offset.zero), s / 2, Paint()..color = color);
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(s * .28, s * .52)
      ..lineTo(s * .44, s * .67)
      ..lineTo(s * .73, s * .36);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .11
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}
