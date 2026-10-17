import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../accounts/account_style.dart';
import '../workspaces/finance_repository.dart';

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
          if (index > 0) const SizedBox(height: 10),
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
                  color: chosen
                      ? accent.withValues(alpha: .10)
                      : theme.colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: chosen ? accent : theme.colorScheme.outlineVariant,
                      width: chosen ? 1.5 : 1,
                    ),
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
                                      Icons.check_rounded,
                                      size: 18,
                                      color: theme.colorScheme.surface,
                                    ),
                                  )
                                : Icon(
                                    Icons.chevron_right_rounded,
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
