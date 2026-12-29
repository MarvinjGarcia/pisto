import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session_controller.dart';
import '../../core/avatar/avatar.dart';
import '../../core/catalogs/timezones.dart';
import '../../core/motion/skeleton.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/searchable_picker.dart';
import '../settings/settings_repository.dart';
import 'form_sheet.dart';
import 'name_sheet.dart';
import 'password_sheet.dart';
import '../../core/widgets/pressable.dart';

/// Inicial en mayúscula para el avatar; «P» si no hay texto.
String avatarInitial(String? text) {
  final trimmed = (text ?? '').trim();
  return trimmed.isEmpty
      ? 'P'
      : String.fromCharCode(trimmed.runes.first).toUpperCase();
}

/// Cómo se nombra una zona: su país («Honduras», «México · centro»), o la ciudad
/// si no está en la lista.
String timezoneLabel(String id) =>
    timezoneCatalog.where((zone) => zone.id == id).firstOrNull?.place ??
    id.split('/').last.replaceAll('_', ' ');

/// «Mi perfil»: el avatar, el correo, el nombre, la zona horaria, la contraseña
/// y la salida. Cada cosa se cambia en su sitio y se guarda en el acto: no queda
/// nada a medio guardar al salir.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.auth,
    required this.onSignOut,
    this.settings,
    this.initial,
    this.onSaved,
  });
  final AuthGateway auth;
  final SettingsRepository? settings;

  /// Lo que la app ya sabía: se enseña mientras llega lo último.
  final ProfileSettings? initial;

  /// El perfil quedó guardado: el nombre también se ve fuera de aquí.
  final ValueChanged<ProfileSettings>? onSaved;
  final VoidCallback onSignOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late ProfileSettings? _profile = widget.initial;
  String? _error;
  bool _saving = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = widget.settings;
    if (settings == null) return;
    final generation = ++_generation;
    setState(() => _error = null);
    try {
      final profile = await settings.profile();
      if (!mounted || generation != _generation) return;
      setState(() => _profile = profile);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      // Con el perfil ya a la vista no se tapa: al guardar se verá si falla.
      if (_profile == null) setState(() => _error = _text(error));
    }
  }

  String _text(Object error) => error is ApiException
      ? error.message
      : 'No pudimos cargar o guardar tu perfil. Revisa tu conexión.';

  /// Guarda y devuelve qué falló, o nada.
  Future<String?> _save(String name, String timezone) async {
    _generation++; // Lo que venga de una lectura anterior ya no vale.
    try {
      await widget.settings!.saveProfile(name, timezone);
    } catch (error) {
      return _text(error);
    }
    final saved = ProfileSettings(name, timezone);
    widget.onSaved?.call(saved);
    if (mounted) setState(() => _profile = saved);
    return null;
  }

  Future<void> _editName({String? timezone}) => showFormSheet<void>(
    context,
    NameSheet(
      name: _profile!.displayName,
      onSave: (name) => _save(name, timezone ?? _profile!.timezone),
    ),
  );

  Future<void> _pickTimezone() async {
    final current = _profile!.timezone.trim();
    final known = timezoneCatalog.any((zone) => zone.id == current);
    final id = await showSearchablePicker<String>(
      context,
      title: 'Zona horaria',
      searchLabel: 'Buscar ciudad o país',
      selected: current,
      items: [
        // Una zona válida que no está en la lista no se pierde.
        if (current.isNotEmpty && !known)
          PickerItem(value: current, title: current, subtitle: 'Zona actual'),
        for (final zone in timezoneCatalog)
          PickerItem(
            value: zone.id,
            title: zone.city,
            subtitle: zone.place,
            search: zone.id,
          ),
      ],
    );
    if (id == null || id == current || !mounted) return;
    // El perfil no se guarda sin nombre: se pide y van juntos.
    if (_profile!.displayName.trim().isEmpty) return _editName(timezone: id);
    setState(() => _saving = true);
    final failure = await _save(_profile!.displayName, id);
    if (!mounted) return;
    setState(() => _saving = false);
    _toast(failure ?? 'Zona horaria guardada.');
  }

  Future<void> _changePassword() async {
    final changed = await showFormSheet<bool>(
      context,
      PasswordSheet(auth: widget.auth),
    );
    if (mounted && changed == true) _toast('Contraseña cambiada.');
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final email = widget.auth.email;
    final profile = _profile;
    final name = profile?.displayName.trim() ?? '';
    final canEdit = widget.settings != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        const ScreenTitle('Mi perfil'),
        const SizedBox(height: 24),
        Center(
          child: AvatarButton(
            initial: avatarInitial(name.isNotEmpty ? name : email),
            size: 88,
          ),
        ),
        if (email != null) ...[
          const SizedBox(height: 14),
          Text(
            email,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
        const SizedBox(height: 24),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                TextButton(onPressed: _load, child: const Text('Reintentar')),
              ],
            ),
          ),
        RowCard(
          children: [
            if (canEdit && profile == null && _error == null)
              for (final width in const [150.0, 190.0])
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 19, 16, 19),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Skeleton(width: width),
                  ),
                ),
            if (canEdit && profile != null) ...[
              CardRow(
                title: 'Nombre',
                value: name.isEmpty ? 'Escríbelo aquí' : name,
                strong: name.isNotEmpty,
                chevron: true,
                onTap: _saving ? null : _editName,
              ),
              CardRow(
                title: 'Zona horaria',
                value: timezoneLabel(profile.timezone),
                strong: true,
                chevron: true,
                onTap: _saving ? null : _pickTimezone,
              ),
            ],
            if (email != null)
              CardRow(
                title: 'Cambiar contraseña',
                chevron: true,
                onTap: _changePassword,
              ),
          ],
        ),
        if (canEdit && profile != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              'Las estadísticas cuentan los días con tu zona horaria. Los movimientos conservan la hora con que los anotaste.',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        const SizedBox(height: 28),
        Center(
          child: TextButton(
            onPressed: widget.onSignOut,
            style: TextButton.styleFrom(
              foregroundColor: PistoColors.of(context).negative,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              textStyle: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('Cerrar sesión'),
          ),
        ),
      ],
    );
  }
}

/// El avatar con su lápiz: tocarlo abre la hoja de avatares.
class AvatarButton extends StatelessWidget {
  const AvatarButton({super.key, required this.initial, required this.size});
  final String initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pencil = size * .3;
    return Tooltip(
      message: 'Cambiar avatar',
      child: Sinks(
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => showAvatarPicker(context, initial: initial),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              PistoAvatar(initial: initial, size: size),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: pencil.clamp(22, 30),
                  height: pencil.clamp(22, 30),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cardColor(context),
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Icon(
                    LucideIcons.pencil,
                    size: pencil.clamp(22, 30) * .5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
