import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const movementFlowScreenKey = ValueKey<String>('movement-flow-screen');

/// El marco de la hoja para registrar: el título con el espacio, el contenido
/// que se desliza y, abajo, los botones, que siguen a la vista con el teclado
/// del dispositivo abierto.
class MovementFlow extends StatelessWidget {
  const MovementFlow({
    super.key,
    required this.workspace,
    required this.content,
    required this.actions,
    required this.onClose,
    this.title = 'Nuevo movimiento',
    this.trailing,
  });

  final String workspace, title;

  /// Junto al botón de cerrar (por ejemplo, «Varios»).
  final Widget? trailing;
  final Widget content, actions;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
                            title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            workspace,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      trailing!,
                      const SizedBox(width: 8),
                    ],
                    IconButton.filledTonal(
                      tooltip: 'Cerrar',
                      onPressed: onClose,
                      style: IconButton.styleFrom(
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurface,
                      ),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: content,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
