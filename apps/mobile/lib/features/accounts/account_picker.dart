import 'package:flutter/material.dart';

import '../workspaces/finance_repository.dart';
import 'account_style.dart';

const accountPickerSheetKey = ValueKey<String>('account-picker-sheet');

ValueKey<String> accountPickerOptionKey(String id) =>
    ValueKey<String>('account-picker-$id');

/// Selector visual de cuentas. El color y el icono no son decorativos al azar:
/// proceden del tipo elegido por la persona al crear o editar cada cuenta.
Future<String?> showAccountPicker(
  BuildContext context, {
  required String title,
  required List<Account> accounts,
  required String? selected,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _AccountPickerSheet(title: title, accounts: accounts, selected: selected),
);

class _AccountPickerSheet extends StatelessWidget {
  const _AccountPickerSheet({
    required this.title,
    required this.accounts,
    required this.selected,
  });

  final String title;
  final List<Account> accounts;
  final String? selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targetHeight = 150.0 + accounts.length * 76;
    final height = targetHeight.clamp(
      280.0,
      MediaQuery.sizeOf(context).height * .72,
    );
    return SizedBox(
      key: accountPickerSheetKey,
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
            child: Row(
              children: [
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'El icono y el color dependen del tipo configurado en cada cuenta.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              itemCount: accounts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final account = accounts[index];
                final style = accountKindStyle(account.kind);
                final accent = accountDisplayColor(account.kind, account.color);
                final chosen = account.id == selected;
                return Semantics(
                  selected: chosen,
                  button: true,
                  child: Material(
                    key: accountPickerOptionKey(account.id),
                    color: chosen
                        ? accent.withValues(alpha: .10)
                        : theme.colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        color: chosen
                            ? accent
                            : theme.colorScheme.outlineVariant,
                        width: chosen ? 1.5 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(context, account.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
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
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${style.label} · ${account.currency}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (chosen)
                              Container(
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
                            else
                              Icon(
                                Icons.chevron_right_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
