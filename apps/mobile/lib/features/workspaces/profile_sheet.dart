import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/theme_controller.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_repository.dart';
import 'finance_repository.dart';
import 'space_style.dart';
import '../../core/widgets/pressable.dart';

/// Lo que se eligió en [ProfileSheet]: se hace al cerrarse.
enum ProfileChoice { profile, space, signOut }

/// Hoja de cuenta, a mano desde cualquier pestaña: quién eres, cambiar de
/// espacio, el tema y salir. Se cierra con lo que se eligió.
class ProfileSheet extends StatelessWidget {
  const ProfileSheet({
    super.key,
    required this.email,
    required this.profile,
    required this.theme,
    required this.workspace,
    this.look,
    this.canChangeSpace = false,
    this.protected = false,
  });
  final String? email;

  /// El perfil que la app ya conoce; si cambia, se ve.
  final ValueListenable<ProfileSettings?> profile;
  final ThemeController theme;
  final Workspace? workspace;

  /// El color y el icono del espacio.
  final SpaceLook? look;
  final bool canChangeSpace, protected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder(
              valueListenable: profile,
              builder: (context, value, _) =>
                  _Person(name: value?.displayName.trim() ?? '', email: email),
            ),
            if (canChangeSpace) ...[
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: look == null
                    ? const Icon(LucideIcons.layers)
                    : SpaceTile(look!, size: 34),
                title: const Text('Cambiar espacio'),
                subtitle: workspace == null
                    ? null
                    : Text(
                        [
                          workspace!.name,
                          workspace!.currency,
                          if (protected) 'Protegido',
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: const Icon(LucideIcons.chevronRight),
                onTap: () => Navigator.pop(context, ProfileChoice.space),
              ),
            ],
            const SizedBox(height: 20),
            Text('Tema', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            ListenableBuilder(
              listenable: theme,
              builder: (context, _) => SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('Sistema'),
                    ),
                    ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro')),
                  ],
                  selected: {theme.mode},
                  onSelectionChanged: (value) => theme.setMode(value.first),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.logOut),
              title: const Text('Cerrar sesión'),
              onTap: () => Navigator.pop(context, ProfileChoice.signOut),
            ),
          ],
        ),
      ),
    );
  }
}

/// El avatar (se cambia tocándolo) y, al lado, quién eres: abre «Mi perfil».
class _Person extends StatelessWidget {
  const _Person({required this.name, required this.email});
  final String name;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = name.isNotEmpty ? name : (email ?? 'Mi cuenta');
    return Row(
      children: [
        AvatarButton(
          initial: avatarInitial(name.isNotEmpty ? name : email),
          size: 52,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Semantics(
            button: true,
            hint: 'Abrir mi perfil',
            child: Sinks(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.pop(context, ProfileChoice.profile),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: theme.textTheme.titleMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (email != null && title != email)
                              Text(
                                email!,
                                style: theme.textTheme.bodySmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(LucideIcons.chevronRight),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
