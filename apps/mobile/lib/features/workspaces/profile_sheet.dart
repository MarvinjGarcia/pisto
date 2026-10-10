import 'package:flutter/material.dart';

import '../../core/auth/session_controller.dart';
import '../../core/theme/theme_controller.dart';
import '../settings/settings_repository.dart';
import 'finance_repository.dart';

/// Hoja de cuenta: identidad, espacio (si hay varios), tema y cierre de sesión.
class ProfileSheet extends StatelessWidget {
  const ProfileSheet({
    super.key,
    required this.auth,
    required this.settings,
    required this.theme,
    required this.spaces,
    required this.selected,
    required this.onSelected,
    required this.onSignOut,
  });
  final AuthGateway auth;
  final SettingsRepository? settings;
  final ThemeController theme;
  final List<Workspace> spaces;
  final String? selected;
  final ValueChanged<String?> onSelected;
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
                    CircleAvatar(
                      radius: 24,
                      child: Text(avatarInitial(name.isNotEmpty ? name : email)),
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
            if (spaces.length > 1) ...[
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                key: ValueKey(selected),
                initialValue: selected,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Espacio financiero',
                ),
                items: spaces
                    .map(
                      (space) => DropdownMenuItem(
                        value: space.id,
                        child: Text(
                          '${space.name} · ${space.currency}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  Navigator.pop(context);
                  onSelected(value);
                },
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
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Oscuro'),
                    ),
                  ],
                  selected: {theme.mode},
                  onSelectionChanged: (value) => theme.setMode(value.first),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout),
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
