import 'package:flutter/material.dart';

import '../../core/widgets/discard_confirmation.dart';
import '../../core/motion/sheets.dart';

/// Abre una hoja con un formulario corto. No se cierra deslizando: ese gesto se
/// salta la pregunta de [FormSheet] y perdería lo escrito.
Future<T?> showFormSheet<T>(BuildContext context, Widget child) =>
    showPistoSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => child,
    );

/// Un formulario corto en una hoja: título, campos, el error si lo hay y los
/// botones. Con algo escrito ([dirty]) pregunta antes de cerrarse; mientras
/// guarda ([busy]), no se cierra.
class FormSheet extends StatelessWidget {
  const FormSheet({
    super.key,
    required this.title,
    required this.children,
    required this.action,
    required this.onSave,
    required this.dirty,
    required this.busy,
    required this.discard,
    this.error,
  });
  final String title, action;
  final List<Widget> children;
  final VoidCallback onSave;
  final bool dirty, busy;

  /// Lo que se perdería al cerrar con cambios.
  final String discard;
  final String? error;

  Future<void> _close(BuildContext context) async {
    if (busy) return;
    if (dirty && !await confirmDiscard(context, message: discard)) return;
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !dirty && !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close(context);
      },
      child: Padding(
        // Sube con el teclado: los botones siguen a la vista.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.titleLarge),
                ),
                const SizedBox(height: 16),
                ...children,
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  overflowSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: busy ? null : () => _close(context),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: busy ? null : onSave,
                      child: Text(busy ? 'Guardando…' : action),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
