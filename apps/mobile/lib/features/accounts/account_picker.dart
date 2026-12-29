import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../workspaces/finance_repository.dart';
import 'account_style.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/motion/sheets.dart';
import '../../core/widgets/pressable.dart';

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
}) => showPistoSheet<String>(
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
                  icon: const Icon(LucideIcons.x),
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
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final account = accounts[index];
                final style = accountKindStyle(account.kind);
                final chosen = account.id == selected;
                return Semantics(
                  selected: chosen,
                  button: true,
                  child: Sinks(
                    child: Material(
                      key: accountPickerOptionKey(account.id),
                      // Filas planas: solo la elegida lleva un fondo tonal y una
                      // palomita de tinta, la misma selección del resto de la app.
                      color: chosen
                          ? theme.colorScheme.surfaceContainerHighest
                          : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          PistoTokens.radiusLg,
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
                                      [
                                        style.label,
                                        account.currency,
                                        if (account.archived) 'Archivada',
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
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
                                    color: theme.colorScheme.onSurface,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    LucideIcons.check,
                                    size: 18,
                                    color: theme.colorScheme.surface,
                                  ),
                                ),
                            ],
                          ),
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
