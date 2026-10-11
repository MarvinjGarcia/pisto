import 'package:flutter/material.dart';

import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';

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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
                child: Row(
                  children: [
                    if (step > 0) ...[
                      IconButton(
                        tooltip: 'Atrás',
                        onPressed: onBack,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        'Nuevo movimiento',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: onClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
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
                        Text(
                          '$workspace · ${step + 1} de 3',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(title, style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 6),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        content,
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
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
    required this.transfer,
    required this.onEditAmount,
    required this.onEditClassification,
  });
  final String amount, kind, account, classification;
  final bool transfer;
  final VoidCallback? onEditAmount, onEditClassification;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(kind, style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Text(amount, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 16),
          _row(context, transfer ? 'Desde' : 'Cuenta', account, onEditAmount),
          const Divider(height: 12),
          _row(
            context,
            transfer ? 'Hacia' : 'Categoría',
            classification,
            onEditClassification,
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value,
    VoidCallback? edit,
  ) => InkWell(
    onTap: edit,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Flexible(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: 12),
          if (edit != null) const Icon(Icons.edit_outlined, size: 18),
        ],
      ),
    ),
  );
}
