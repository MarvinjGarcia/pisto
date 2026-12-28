import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/semantic_colors.dart';

const movementFlowScreenKey = ValueKey<String>('movement-flow-screen');

/// El marco de la hoja para registrar: el título con el espacio, el contenido
/// que se desliza y, abajo, los botones, que siguen a la vista con el teclado
/// del dispositivo abierto.
///
/// Con [pinned] y [keypad] (Registrar) el importe queda fijo arriba y el teclado
/// de la hoja, entero, abajo: solo se desliza lo de en medio, si no cabe. Las
/// teclas se ajustan al alto que haya. En una pantalla muy baja o con letra
/// grande no hay sitio para tanto y todo se desliza junto.
class MovementFlow extends StatefulWidget {
  const MovementFlow({
    super.key,
    required this.workspace,
    required this.content,
    required this.actions,
    required this.onClose,
    this.title = 'Nuevo movimiento',
    this.trailing,
    this.pinned,
    this.keypad,
    this.notice,
  });

  final String workspace, title;

  /// Junto al botón de cerrar (por ejemplo, «Varios»).
  final Widget? trailing;
  final Widget content, actions;
  final VoidCallback? onClose;

  /// Lo que no se desliza, encima del contenido.
  final Widget? pinned;

  /// El teclado de la hoja, con el alto que le toca a cada tecla.
  final Widget Function(double keyHeight)? keypad;

  /// Un aviso breve en lugar del nombre del espacio («Guardado…»).
  final String? notice;

  @override
  State<MovementFlow> createState() => _MovementFlowState();
}

class _MovementFlowState extends State<MovementFlow> {
  // Al abrirse el teclado del dispositivo la hoja puede cambiar de disposición:
  // con estas claves los campos se mudan sin perder el foco ni lo escrito.
  final _pinnedKey = GlobalKey(), _contentKey = GlobalKey();

  /// Lo que ocupan, a tamaño normal, lo fijo y lo de en medio.
  static const _fields = 382.0;
  static const _side = 20.0;

  Widget _body(BuildContext context, BoxConstraints box) {
    final content = KeyedSubtree(key: _contentKey, child: widget.content);
    if (widget.pinned == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(_side, 12, _side, 16),
        child: content,
      );
    }
    final pinned = KeyedSubtree(key: _pinnedKey, child: widget.pinned!);
    final keypad = widget.keypad;
    final fits =
        MediaQuery.textScalerOf(context).scale(1) <= 1.3 &&
        box.maxHeight >= (keypad == null ? 240 : 400);
    if (!fits) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(_side, 10, _side, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pinned,
            const SizedBox(height: 14),
            content,
            if (keypad != null) ...[const SizedBox(height: 14), keypad(48)],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(_side, 10, _side, 0),
          child: pinned,
        ),
        Expanded(
          child: ClipRect(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(_side, 12, _side, 6),
              child: content,
            ),
          ),
        ),
        if (keypad != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(_side, 6, _side, 2),
            child: keypad(((box.maxHeight - _fields - 32) / 4).clamp(40, 54)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final notice = widget.notice;
    return Scaffold(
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
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Semantics(
                            liveRegion: notice != null,
                            child: Text(
                              notice ?? widget.workspace,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: notice == null
                                    ? colors.onSurfaceVariant
                                    : PistoColors.of(context).actionText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      widget.trailing!,
                      const SizedBox(width: 8),
                    ],
                    IconButton.filledTonal(
                      tooltip: 'Cerrar',
                      onPressed: widget.onClose,
                      style: IconButton.styleFrom(
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurface,
                      ),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
              ),
              Expanded(child: LayoutBuilder(builder: _body)),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: widget.actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
