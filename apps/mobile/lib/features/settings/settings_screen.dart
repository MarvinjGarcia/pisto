import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/catalogs/timezones.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/picker_field.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/searchable_picker.dart';
import '../workspaces/finance_repository.dart';
import 'privacy_section.dart';
import 'settings_section.dart';
import '../workspaces/workspaces_screen.dart' show workspaceRole;
import 'mascot_picker.dart';
import 'theme_picker.dart';
import 'biometric_section.dart';
import '../../core/motion/motion.dart';
import 'settings_repository.dart';
import '../../core/widgets/pisto_loader.dart';

/// Dónde abre Configuración: Más tiene accesos a Apariencia y a Seguridad.
enum SettingsFocus { appearance, security }

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.workspace,
    required this.repository,
    required this.theme,
    this.onManageSpaces,
    this.focus,
  });
  final Workspace workspace;

  /// El apartado que se muestra al abrir; sin él, desde arriba.
  final SettingsFocus? focus;
  final SettingsRepository repository;
  final ThemeController theme;

  /// Abre Espacios, donde se cambian el nombre y la moneda del espacio, y
  /// devuelve cómo quedó el actual. Sin él, el espacio solo se muestra.
  final Future<Workspace?> Function()? onManageSpaces;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _profileForm = GlobalKey<FormState>();
  final _displayName = TextEditingController(),
      _timezone = TextEditingController();
  bool _loading = true, _busy = false, _ready = false;
  String? _error, _message;

  /// El espacio actual tal como se muestra; se actualiza al volver de Espacios.
  late Workspace _space = widget.workspace;

  final _appearanceKey = GlobalKey(), _securityKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Lleva la vista al apartado pedido (y otra vez cuando el perfil aparece
  /// arriba y lo empuja hacia abajo).
  void _reveal() {
    final focus = widget.focus;
    if (focus == null || !mounted) return;
    final target = switch (focus) {
      SettingsFocus.appearance => _appearanceKey,
      SettingsFocus.security => _securityKey,
    }.currentContext;
    if (target == null) return;
    final box = target.findRenderObject();
    final position = Scrollable.maybeOf(target)?.position;
    if (box == null || position == null) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    // Un poco por debajo del borde: la barra de arriba no tapa su título.
    final to = (viewport.getOffsetToReveal(box, 0).offset - 64).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final duration = motionDuration(context, PistoMotion.standard);
    if (duration == Duration.zero) {
      position.jumpTo(to);
    } else {
      position.animateTo(to, duration: duration, curve: PistoMotion.curve);
    }
  }

  @override
  void dispose() {
    _displayName.dispose();
    _timezone.dispose();
    super.dispose();
  }

  Future<void> _manageSpaces() async {
    final open = widget.onManageSpaces;
    if (open == null) return;
    final updated = await open();
    if (mounted && updated != null) setState(() => _space = updated);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await widget.repository.profile();
      if (!mounted) return;
      _displayName.text = profile.displayName;
      _timezone.text = profile.timezone;
      setState(() => _ready = true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    } catch (error) {
      if (mounted) setState(() => _error = _safeError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickTimezone() async {
    final current = _timezone.text.trim();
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
    if (id != null && mounted) setState(() => _timezone.text = id);
  }

  String _safeError(Object error) => error is ApiException
      ? error.message
      : 'No pudimos cargar o guardar la configuración.';
  String? _required(String? value) => value == null || value.trim().isEmpty
      ? 'Este campo es obligatorio.'
      : value.trim().length > 100
      ? 'Usa máximo 100 caracteres.'
      : null;
  Future<void> _save() async {
    if (_busy || _loading) return;
    if (!_profileForm.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.repository.saveProfile(
        _displayName.text.trim(),
        _timezone.text.trim(),
      );
      if (mounted) setState(() => _message = 'Cambios guardados.');
    } catch (error) {
      if (mounted) setState(() => _error = _safeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disabled = _loading || _busy;
    final space = _space;
    // Una columna, no una lista perezosa: así el apartado pedido ya existe
    // para llevar la vista hasta él.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenTitle('Configuración'),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: scheme.error)),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(liveRegion: true, child: Text(_message!)),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: PistoLoader()),
            ),
          if (!_ready && !_loading)
            TextButton(onPressed: _load, child: const Text('Reintentar')),
          if (_ready)
            SettingsSection(
              first: true,
              icon: LucideIcons.user,
              title: 'Mi perfil',
              subtitle: 'Cómo te ve Pisto y con qué hora cuenta los días.',
              child: Form(
                key: _profileForm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _displayName,
                      enabled: !disabled,
                      maxLength: 100,
                      decoration: const InputDecoration(
                        labelText: 'Nombre visible',
                        counterText: '',
                      ),
                      validator: _required,
                    ),
                    const SizedBox(height: 16),
                    PickerField(
                      label: 'Zona horaria',
                      value: _timezone.text.isEmpty
                          ? 'Elegir…'
                          : '${_timezone.text.split('/').last.replaceAll('_', ' ')} · ${timezonePlace(_timezone.text)}',
                      helper: 'Las estadísticas cuentan los días con esta zona; los movimientos conservan su hora original.',
                      onTap: disabled ? null : _pickTimezone,
                    ),
                    const SizedBox(height: 12),
                    // Un botón del ancho de su texto, a la derecha: no una barra
                    // de lado a lado en medio del formulario.
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: disabled ? null : _save,
                        child: const Text('Guardar perfil'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // El espacio se edita en un solo sitio, Espacios; aquí solo se ve cuál
          // es y se llega a él de un toque.
          SettingsSection(
            first: !_ready,
            icon: LucideIcons.layers,
            title: 'Espacio actual',
            subtitle: 'Su nombre y su moneda se cambian en Espacios.',
            child: _SpaceRow(
              space: space,
              onTap: widget.onManageSpaces == null ? null : _manageSpaces,
            ),
          ),
          SettingsSection(
            key: _appearanceKey,
            icon: LucideIcons.palette,
            title: 'Apariencia',
            subtitle: 'Tema, modo y temporadas. Se guarda en este dispositivo.',
            child: AppearanceControls(theme: widget.theme),
          ),
          const SettingsSection(
            icon: LucideIcons.pawPrint,
            title: 'Mascota',
            subtitle:
                'Quién te acompaña en la app. Se guarda en este dispositivo.',
            child: MascotPicker(),
          ),
          // Seguridad y privacidad solo aparecen si este dispositivo las ofrece.
          Column(
            key: _securityKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [BiometricSection(), PrivacySection()],
          ),
        ],
      ),
    );
  }
}

/// El espacio actual en una fila: icono, nombre, moneda y tu papel en él. Si se
/// puede, tocarla abre Espacios.
class _SpaceRow extends StatelessWidget {
  const _SpaceRow({required this.space, this.onTap});
  final Workspace space;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: .6),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      space.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${space.currency} · ${currencyName(space.currency)} · ${workspaceRole(space.role)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Text(
                  'Gestionar',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.tertiary,
                  ),
                ),
                Icon(LucideIcons.chevronRight, color: scheme.tertiary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
