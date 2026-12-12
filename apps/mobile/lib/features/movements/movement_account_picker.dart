import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../accounts/account_style.dart';
import '../workspaces/finance_repository.dart';
import '../../core/theme/tokens.g.dart';

ValueKey<String> movementAccountOptionKey(String id) =>
    ValueKey<String>('movement-account-$id');

/// Cuentas visibles directamente en el paso de una transferencia. Al haber
/// pocas opciones, una lista de tarjetas evita abrir otra superficie modal.
class MovementAccountPicker extends StatelessWidget {
  const MovementAccountPicker({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
  });

  final List<Account> accounts;
  final String? selected;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var index = 0; index < accounts.length; index++) ...[
          if (index > 0) const SizedBox(height: 4),
          Builder(
            builder: (context) {
              final account = accounts[index];
              final style = accountKindStyle(account.kind);
              final accent = accountDisplayColor(account.kind, account.color);
              final chosen = account.id == selected;
              return Semantics(
                button: true,
                selected: chosen,
                child: Material(
                  key: movementAccountOptionKey(account.id),
                  // Solo la cuenta elegida lleva marco; el resto son filas planas.
                  color: chosen
                      ? accent.withValues(alpha: .10)
                      : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
                    side: chosen
                        ? BorderSide(color: accent, width: 1.5)
                        : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onSelected == null
                        ? null
                        : () => onSelected!(account.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          AccountDot(
                            kind: account.kind,
                            icon: account.icon,
                            color: account.color,
                            size: 42,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  account.name,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${style.label} · ${account.currency}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: motionDuration(
                              context,
                              const Duration(milliseconds: 160),
                            ),
                            child: chosen
                                ? Container(
                                    key: const ValueKey('chosen'),
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: accent,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      LucideIcons.check,
                                      size: 18,
                                      color: theme.colorScheme.surface,
                                    ),
                                  )
                                : Icon(
                                    LucideIcons.chevronRight,
                                    key: const ValueKey('available'),
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
