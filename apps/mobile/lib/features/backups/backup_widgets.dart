import 'package:flutter/material.dart';

/// Un dato con su icono en un círculo tonal: «Lleva tus cuentas…», «No lleva
/// contraseñas…». Más fácil de recorrer que un párrafo.
class BackupFact extends StatelessWidget {
  const BackupFact({
    super.key,
    required this.icon,
    required this.text,
    this.muted = false,
  });
  final IconData icon;
  final String text;

  /// Lo que no está (va más apagado).
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 15,
              color: muted ? scheme.onSurfaceVariant : scheme.onSurface,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: muted ? scheme.onSurfaceVariant : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Una fila de tarjeta que se despliega: lo que conviene tener a mano sin que ocupe
/// la pantalla.
class BackupFold extends StatelessWidget {
  const BackupFold({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.color,
    this.open = false,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  /// El del icono; por defecto, el del texto.
  final Color? color;

  /// Empieza desplegada.
  final bool open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      initiallyExpanded: open,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: Icon(
        icon,
        size: 20,
        color: color ?? theme.colorScheme.onSurface,
      ),
      iconColor: theme.colorScheme.onSurfaceVariant,
      collapsedIconColor: theme.colorScheme.onSurfaceVariant,
      textColor: theme.colorScheme.onSurface,
      title: Text(
        title,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      children: children,
    );
  }
}

/// Lo que pasó con lo último que se pidió, dicho también en voz alta.
class BackupNotice extends StatelessWidget {
  const BackupNotice(this.text, {super.key, this.failed = false});
  final String text;
  final bool failed;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: failed ? Theme.of(context).colorScheme.error : null,
      ),
    ),
  );
}

/// Por qué «Atrás» no sale todavía. Con [onLeave] se puede salir igual.
void sayStillBusy(
  BuildContext context,
  String text, {
  String leave = 'Salir',
  VoidCallback? onLeave,
}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text),
      persist: false,
      action: onLeave == null
          ? null
          : SnackBarAction(label: leave, onPressed: onLeave),
    ),
  );
