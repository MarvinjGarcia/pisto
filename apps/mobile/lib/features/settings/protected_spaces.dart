import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/phone_unlock.dart';
import '../../core/auth/workspace_protection.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/whole_words.dart';
import '../workspaces/space_style.dart';
import 'group_title.dart';
import '../../core/widgets/pressable.dart';

/// «Espacios con su propio bloqueo»: cada uno con su candado, abierto o cerrado.
/// Piden confirmar quién eres al entrar, aunque la app ya esté abierta. Cambiar
/// uno también lo pide.
class ProtectedSpaces extends StatelessWidget {
  const ProtectedSpaces({super.key, required this.protection, this.styles});
  final WorkspaceProtection protection;
  final SpaceStyles? styles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([protection, styles]),
      builder: (context, _) {
        if (!protection.ready || protection.spaces.isEmpty) {
          return const SizedBox.shrink();
        }
        final message = protection.message;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 26),
            const GroupTitle('Espacios con su propio bloqueo'),
            RowCard(
              children: [
                for (final MapEntry(key: id, value: name)
                    in protection.spaces.entries)
                  _SpaceRow(
                    name: name,
                    tile: switch (styles) {
                      final styles? => SpaceTile(
                        styles.look(id, name),
                        size: 40,
                      ),
                      null => null,
                    },
                    locked: protection.isProtected(id),
                    onTap: protection.busy
                        ? null
                        : () => protection.setProtected(
                            id,
                            !protection.isProtected(id),
                          ),
                  ),
              ],
            ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SpaceRow extends StatelessWidget {
  const _SpaceRow({
    required this.name,
    required this.tile,
    required this.locked,
    required this.onTap,
  });
  final String name;
  final Widget? tile;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = locked
        ? 'Pide ${PhoneUnlock.biometric} al entrar'
        : 'Se abre directo';
    return Semantics(
      button: true,
      toggled: locked,
      enabled: onTap != null,
      label: 'Proteger $name',
      value: state,
      excludeSemantics: true,
      onTap: onTap,
      child: Sinks(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                if (tile case final tile?) ...[tile, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WholeWords(
                        name,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      GroupNote(state),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: locked
                        ? PistoColors.of(context).income
                        : scheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    locked ? LucideIcons.lock : LucideIcons.lockOpen,
                    size: 18,
                    color: locked
                        ? cardColor(context)
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
