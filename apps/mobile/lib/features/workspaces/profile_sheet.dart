import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/session_controller.dart';
import '../../core/avatar/avatar.dart';
import '../../core/theme/theme_controller.dart';
import '../settings/settings_repository.dart';
import 'finance_repository.dart';

/// Hoja de cuenta: identidad, cambio de espacio, tema y cierre de sesión.
class ProfileSheet extends StatelessWidget {
  const ProfileSheet({
    super.key,
    required this.auth,
    required this.settings,
    required this.theme,
    required this.workspace,
    this.onChangeSpace,
    this.protected = false,
    required this.onSignOut,
  });
  final AuthGateway auth;
  final SettingsRepository? settings;
  final ThemeController theme;
  final Workspace? workspace;
  final VoidCallback? onChangeSpace;
  final bool protected;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final email = auth.email;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FutureBuilder<ProfileSettings?>(
              future: _profile(),
              builder: (context, snapshot) {
                final name = snapshot.data?.displayName ?? '';
                final title = name.isNotEmpty ? name : (email ?? 'Mi cuenta');
                return Row(
                  children: [
                    // Tocarlo abre la hoja de avatares.
                    Tooltip(
                      message: 'Cambiar avatar',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => showAvatarPicker(
                          context,
                          initial: avatarInitial(
                            name.isNotEmpty ? name : email,
                          ),
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            PistoAvatar(
                              initial: avatarInitial(
                                name.isNotEmpty ? name : email,
                              ),
                              size: 52,
                            ),
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerLowest,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                  ),
                                ),
                                child: const Icon(LucideIcons.pencil, size: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (email != null && title != email)
                            Text(
                              email,
                              style: Theme.of(context).textTheme.bodySmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            if (onChangeSpace != null) ...[
              const SizedBox(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  protected ? LucideIcons.lock : LucideIcons.layers,
                ),
                title: const Text('Cambiar espacio'),
                subtitle: workspace == null
                    ? null
                    : Text(
                        '${workspace!.name} · ${workspace!.currency}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: const Icon(LucideIcons.chevronRight),
                onTap: onChangeSpace,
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
              onTap: () {
                Navigator.pop(context);
                onSignOut();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<ProfileSettings?> _profile() async {
    try {
      return await settings?.profile();
    } catch (_) {
      return null; // El perfil es opcional: sin él se muestra el correo.
    }
  }
}

/// Inicial en mayúscula para el avatar; «P» si no hay texto.
String avatarInitial(String? text) {
  final trimmed = (text ?? '').trim();
  return trimmed.isEmpty
      ? 'P'
      : String.fromCharCode(trimmed.runes.first).toUpperCase();
}
