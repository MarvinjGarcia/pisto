import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/tokens.g.dart';

const movementFlowScreenKey = ValueKey<String>('movement-flow-screen');

/// The quiet frame shared by the three creation steps. Only the content scrolls;
/// the primary action stays reachable when the device keyboard is open.
class MovementFlow extends StatelessWidget {
  const MovementFlow({
    super.key,
    required this.step,
    required this.workspace,
    required this.title,
    required this.subtitle,
    required this.content,
    required this.actions,
    required this.onClose,
    required this.onBack,
  });

  final int step;
  final String workspace, title, subtitle;
  final Widget content, actions;
  final VoidCallback? onClose, onBack;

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
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 4),
                child: Row(
                  children: [
                    if (step > 0) ...[
                      IconButton(
                        tooltip: 'Atrás',
                        onPressed: onBack,
                        icon: const Icon(LucideIcons.arrowLeft),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nuevo movimiento',
                            style: theme.textTheme.titleLarge,
                          ),
                          // El espacio donde se registra, discreto: el número del
                          // paso ya lo dicen las barras de abajo.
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
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: onClose,
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                child: Semantics(
                  label: 'Paso ${step + 1} de 3',
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: AnimatedContainer(
                            duration: motionDuration(
                              context,
                              const Duration(milliseconds: 180),
                            ),
                            height: 3,
                            decoration: BoxDecoration(
                              color: i <= step
                                  ? colors.onSurface
                                  : colors.outlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ContentTransition(
                  changeKey: step,
                  order: step,
                  offset: const Offset(.045, 0),
                  child: SingleChildScrollView(
                    key: ValueKey(step),
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Un paso sin título (el primero) va directo al contenido:
                        // no hace falta explicar lo evidente.
                        if (title.isNotEmpty) ...[
                          Text(title, style: theme.textTheme.headlineSmall),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              subtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                        ],
                        content,
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
                child: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single, legible summary instead of stacking form controls on the last step.
class MovementReview extends StatelessWidget {
  const MovementReview({
    super.key,
    required this.amount,
    required this.kind,
    required this.account,
    required this.classification,
    required this.accountLeading,
    required this.classificationLeading,
    required this.transfer,
    required this.onEditAmount,
    required this.onEditClassification,
    required this.details,
  });
  final String amount, kind, account, classification;
  final Widget accountLeading, classificationLeading, details;
  final bool transfer;
  final VoidCallback? onEditAmount, onEditClassification;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(PistoTokens.radiusXl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(kind, style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Text(amount, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 16),
          _row(
            context,
            transfer ? 'Desde' : 'Cuenta',
            account,
            accountLeading,
            onEditAmount,
          ),
          const Divider(height: 12),
          _row(
            context,
            transfer ? 'Hacia' : 'Categoría',
            classification,
            classificationLeading,
            onEditClassification,
          ),
          const Divider(height: 20),
          details,
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value,
    Widget leading,
    VoidCallback? edit,
  ) => InkWell(
    onTap: edit,
    borderRadius: BorderRadius.circular(PistoTokens.radiusSm),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(value, style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
          ),
          if (edit != null) ...[
            const SizedBox(width: 12),
            if (MediaQuery.textScalerOf(context).scale(1) <= 1.4)
              Text(
                'Cambiar',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(width: 4),
            const Icon(LucideIcons.chevronRight, size: 20),
          ],
        ],
      ),
    ),
  );
}
