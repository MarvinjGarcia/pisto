import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';

/// Un dato con su icono en un círculo tonal: «Incluye cuentas…», «No incluye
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

/// Un aviso que no se puede pasar por alto: caja con un tinte del color dado,
/// icono, título en negrita y explicación.
class BackupCallout extends StatelessWidget {
  const BackupCallout({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.color,
  });
  final IconData icon;
  final String title, message;

  /// Por defecto, el rojo de los avisos.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = color ?? theme.colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          tone.withValues(alpha: .08),
          theme.colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tone.withValues(alpha: .25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tone),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(color: tone),
                ),
                const SizedBox(height: 2),
                Text(message, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Encabezado de un paso: número en un círculo y qué se hace. El paso actual va
/// en tinta; los que aún no tocan, apagados.
class BackupStep extends StatelessWidget {
  const BackupStep({
    super.key,
    required this.number,
    required this.title,
    this.active = true,
  });
  final int number;
  final String title;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      header: true,
      child: Row(
        children: [
          AnimatedContainer(
            duration: motionDuration(context, PistoMotion.standard),
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? scheme.onSurface : scheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelLarge?.copyWith(
                color: active ? scheme.surface : scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: active ? null : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// El archivo como objeto: una ficha con icono de documento, su nombre y un
/// detalle.
class BackupFileTile extends StatelessWidget {
  const BackupFileTile({super.key, required this.name, required this.detail});
  final String name, detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(6),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: Icon(LucideIcons.fileText, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
