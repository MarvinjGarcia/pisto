import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/staggered_entry.dart';

const movementFlowScreenKey = ValueKey<String>('movement-flow-screen');

/// El marco de la hoja para registrar: una fila arriba con el título (o, al
/// registrar, el tipo de movimiento) y cerrar, el contenido que se desliza y,
/// abajo, los botones, que siguen a la vista con el teclado del dispositivo
/// abierto.
///
/// Con [pinned] y [keypad] (Registrar) el importe queda fijo arriba y el teclado
/// de la hoja, entero, abajo: solo se desliza lo de en medio, si no cabe. Las
/// teclas se ajustan al alto que haya. En una pantalla muy baja o con letra
/// grande no hay sitio para tanto y todo se desliza junto.
class MovementFlow extends StatefulWidget {
  const MovementFlow({
    super.key,
    required this.label,
    required this.header,
    required this.content,
    required this.actions,
    required this.onClose,
    this.trailing,
    this.pinned,
    this.keypad,
  });

  /// Cómo se llama la hoja para los lectores de pantalla.
  final String label;

  /// Lo que va a la izquierda de cerrar, en la misma fila.
  final Widget header;

  /// Junto al botón de cerrar (por ejemplo, «Varios»).
  final Widget? trailing;

  /// Lo de en medio. Con `compact` hay poco alto (un teléfono bajo) y debe
  /// ocupar menos.
  final Widget Function(bool compact) content;
  final Widget actions;
  final VoidCallback? onClose;

  /// Lo que no se desliza, encima del contenido.
  final Widget? pinned;

  /// El teclado de la hoja, con el alto que le toca a cada tecla.
  final Widget Function(double keyHeight)? keypad;

  @override
  State<MovementFlow> createState() => _MovementFlowState();
}

class _MovementFlowState extends State<MovementFlow> {
  // Al abrirse el teclado del dispositivo la hoja puede cambiar de disposición:
  // con estas claves los campos se mudan sin perder el foco ni lo escrito.
  final _pinnedKey = GlobalKey(), _contentKey = GlobalKey();

  /// Solo al abrirse llegan por partes (el importe, lo de en medio, el teclado
  /// y los botones). Lo que se monte después, como el teclado al cerrar la
  /// nota, aparece ya en su sitio.
  bool _arrived = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _arrived = true);
  }

  Widget _part(int order, Widget child) => StaggeredEntry(
    index: order,
    enabled: !_arrived,
    step: const Duration(milliseconds: 70),
    child: child,
  );

  /// Lo que ocupan, a tamaño normal, lo fijo y lo de en medio (entero y en su
  /// versión corta, con los márgenes).
  static const _fixed = 130.0, _full = 268.0, _short = 186.0;
  static const _minKey = 42.0, _maxKey = 58.0;
  static const _side = 20.0;

  Widget _body(BuildContext context, BoxConstraints box) {
    Widget content(bool compact) => KeyedSubtree(
      key: _contentKey,
      child: _part(3, widget.content(compact)),
    );
    if (widget.pinned == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(_side, 12, _side, 16),
        child: content(false),
      );
    }
    final pinned = KeyedSubtree(
      key: _pinnedKey,
      child: _part(2, widget.pinned!),
    );
    final keypad = widget.keypad;
    final fits =
        MediaQuery.textScalerOf(context).scale(1) <= 1.3 &&
        box.maxHeight >= (keypad == null ? 240 : 400);
    if (!fits) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(_side, 0, _side, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pinned,
            const SizedBox(height: 14),
            content(false),
            if (keypad != null) ...[const SizedBox(height: 14), keypad(52)],
          ],
        ),
      );
    }
    final left = box.maxHeight - _fixed;
    final compact = keypad != null && left - _full < _minKey * 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _side),
          child: pinned,
        ),
        Expanded(
          child: ClipRect(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(_side, 14, _side, 6),
              child: content(compact),
            ),
          ),
        ),
        if (keypad != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _part(
              4,
              keypad(
                ((left - (compact ? _short : _full)) / 4).clamp(
                  _minKey,
                  _maxKey,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.label,
      child: Scaffold(
        key: movementFlowScreenKey,
        resizeToAvoidBottomInset: false,
        body: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 2),
                  child: Row(
                    children: [
                      Expanded(child: widget.header),
                      const SizedBox(width: 6),
                      ?widget.trailing,
                      IconButton.filledTonal(
                        tooltip: 'Cerrar',
                        onPressed: widget.onClose,
                        style: movementFlowButtonStyle(colors),
                        icon: const Icon(LucideIcons.x, size: 20),
                      ),
                    ],
                  ),
                ),
                Expanded(child: LayoutBuilder(builder: _body)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: _part(5, widget.actions),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Los botones redondos de la fila de arriba (cerrar, «Varios»).
ButtonStyle movementFlowButtonStyle(ColorScheme colors) => IconButton.styleFrom(
  backgroundColor: colors.surfaceContainerHighest,
  foregroundColor: colors.onSurface,
);

/// El título de la hoja, cuando arriba no va el tipo de movimiento: qué se hace
/// y, debajo, el espacio.
class MovementFlowTitle extends StatelessWidget {
  const MovementFlowTitle(this.title, {super.key, this.detail});
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (detail case final detail?)
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
