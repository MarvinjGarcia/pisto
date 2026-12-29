import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/workspace_protection.dart';
import 'finance_repository.dart';
import 'space_style.dart';
import '../../core/widgets/pressable.dart';

String workspaceRole(String role) =>
    const {
      'owner': 'Propietario',
      'admin': 'Administrador',
      'member': 'Miembro',
      'viewer': 'Solo lectura',
    }[role] ??
    role;

/// Los espacios, en una hoja: tocar uno lo usa (se cierra con su id) y su lápiz lo
/// edita sin salir de ella. Al final, crear otro.
class SpacesSheet extends StatelessWidget {
  const SpacesSheet({
    super.key,
    required this.spaces,
    required this.styles,
    required this.active,
    required this.onEdit,
    this.protection,
    this.onCreate,
  });

  /// La lista de la app: si llega otra (uno creado en otro teléfono, un nombre
  /// nuevo), se ve aquí al momento.
  final ValueListenable<List<Workspace>> spaces;
  final SpaceStyles styles;
  final String? active;
  final WorkspaceProtection? protection;
  final ValueChanged<Workspace> onEdit;

  /// Crear otro; se cierra con el nuevo si se creó.
  final Future<String?> Function()? onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([spaces, styles, protection]),
        builder: (context, _) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          children: [
            Semantics(
              header: true,
              child: Text('Tus espacios', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 8),
            for (final space in spaces.value)
              _SpaceRow(
                space: space,
                look: styles.look(space.id, space.name),
                active: space.id == active,
                protected: protection?.isProtected(space.id) == true,
                onTap: () => Navigator.pop(context, space.id),
                onEdit: () => onEdit(space),
              ),
            if (onCreate != null) ...[
              const SizedBox(height: 8),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 60,
                leading: const SizedBox(
                  width: 40,
                  child: Icon(LucideIcons.plus),
                ),
                title: const Text('Nuevo espacio'),
                // Con uno solo todavía no se sabe para qué sirve otro.
                subtitle: spaces.value.length > 1
                    ? null
                    : const Text(
                        'Separa las cuentas de tu negocio, tu casa o un viaje.',
                      ),
                onTap: () async {
                  final created = await onCreate!();
                  if (created != null && context.mounted) {
                    Navigator.pop(context, created);
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SpaceRow extends StatelessWidget {
  const _SpaceRow({
    required this.space,
    required this.look,
    required this.active,
    required this.protected,
    required this.onTap,
    required this.onEdit,
  });
  final Workspace space;
  final SpaceLook look;
  final bool active, protected;
  final VoidCallback onTap, onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.colorScheme.onSurfaceVariant;
    // «Propietario» no dice nada: casi siempre lo eres. Lo demás, sí.
    final detail = [
      space.currency,
      if (space.role != 'owner') workspaceRole(space.role),
      if (protected) 'Protegido',
      if (active) 'En uso',
    ].join(' · ');
    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              button: true,
              selected: active,
              child: Sinks(
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(14),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 60),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          SpaceTile(look),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  space.name,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontWeight: active
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      if (protected)
                                        WidgetSpan(
                                          alignment:
                                              PlaceholderAlignment.middle,
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                              right: 4,
                                            ),
                                            child: Icon(
                                              LucideIcons.lock,
                                              size: 12,
                                              color: soft,
                                            ),
                                          ),
                                        ),
                                      TextSpan(text: detail),
                                    ],
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: soft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (active) ...[
                            const SizedBox(width: 8),
                            const ExcludeSemantics(
                              child: Icon(LucideIcons.check, size: 20),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Editar ${space.name}',
          onPressed: onEdit,
          icon: Icon(LucideIcons.pencil, size: 18, color: soft),
        ),
      ],
    );
  }
}
