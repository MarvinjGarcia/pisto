import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/catalogs/timezones.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/picker_field.dart';
import '../../core/widgets/searchable_picker.dart';
import '../workspaces/finance_repository.dart';
import 'privacy_section.dart';
import 'biometric_section.dart';
import 'settings_repository.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.workspace,
    required this.repository,
    required this.theme,
    required this.onWorkspaceSaved,
  });
  final Workspace workspace;
  final SettingsRepository repository;
  final ThemeController theme;
  final ValueChanged<WorkspaceSettings> onWorkspaceSaved;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _profileForm = GlobalKey<FormState>(),
      _workspaceForm = GlobalKey<FormState>();
  final _displayName = TextEditingController(),
      _timezone = TextEditingController(),
      _name = TextEditingController(),
      _currency = TextEditingController();
  bool _loading = true, _busy = false, _ready = false;
  String? _error, _message;
  bool get _canManage => ['owner', 'admin'].contains(widget.workspace.role);
  @override
  void initState() {
    super.initState();
    _name.text = widget.workspace.name;
    _currency.text = widget.workspace.currency;
    _load();
  }

  @override
  void dispose() {
    _displayName.dispose();
    _timezone.dispose();
    _name.dispose();
    _currency.dispose();
    super.dispose();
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

  Future<void> _pickCurrency() async {
    final current = _currency.text.trim().toUpperCase();
    final known = currencyCatalog.any((currency) => currency.code == current);
    final code = await showSearchablePicker<String>(
      context,
      title: 'Moneda base',
      searchLabel: 'Buscar moneda',
      selected: current,
      items: [
        if (current.isNotEmpty && !known)
          PickerItem(value: current, title: current, subtitle: 'Moneda actual'),
        for (final currency in currencyCatalog)
          PickerItem(
            value: currency.code,
            title: '${currency.code} · ${currency.name}',
          ),
      ],
    );
    if (code != null && mounted) setState(() => _currency.text = code);
  }

  String _safeError(Object error) => error is ApiException
      ? error.message
      : 'No pudimos cargar o guardar la configuración.';
  String? _required(String? value) => value == null || value.trim().isEmpty
      ? 'Este campo es obligatorio.'
      : value.trim().length > 100
      ? 'Usa máximo 100 caracteres.'
      : null;
  Future<void> _save(bool profile) async {
    if (_busy || _loading || (!profile && !_canManage)) return;
    if (!(profile ? _profileForm : _workspaceForm).currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      if (profile) {
        await widget.repository.saveProfile(
          _displayName.text.trim(),
          _timezone.text.trim(),
        );
      } else {
        final result = await widget.repository.saveWorkspace(
          widget.workspace.id,
          _name.text.trim(),
          _currency.text.trim().toUpperCase(),
        );
        if (!mounted) return;
        _name.text = result.name;
        _currency.text = result.currency;
        widget.onWorkspaceSaved(result);
      }
      if (mounted) setState(() => _message = 'Cambios guardados.');
    } catch (error) {
      if (mounted) setState(() => _error = _safeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _loading || _busy;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Configuración',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_message != null) Text(_message!),
        if (_loading) const Center(child: CircularProgressIndicator()),
        if (!_ready && !_loading)
          TextButton(onPressed: _load, child: const Text('Reintentar')),
        if (_ready)
          Form(
            key: _profileForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                Text(
                  'Mi perfil',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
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
                // Un botón del ancho de su texto, a la derecha: no una barra de
                // lado a lado en medio de un formulario largo.
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: disabled ? null : () => _save(true),
                    child: const Text('Guardar perfil'),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        const Divider(height: 1),
        const SizedBox(height: 24),
        Form(
          key: _workspaceForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Espacio financiero',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (!_canManage)
                const Text(
                  'Solo el propietario y los administradores pueden modificar este espacio.',
                ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                enabled: !disabled && _canManage,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Nombre del espacio',
                  counterText: '',
                ),
                validator: _required,
              ),
              const SizedBox(height: 16),
              PickerField(
                label: 'Moneda base',
                value:
                    '${_currency.text.toUpperCase()} · ${currencyName(_currency.text.toUpperCase())}',
                helper: 'Cambiarla no convierte saldos ni cambia la moneda de cuentas o movimientos existentes.',
                onTap: disabled || !_canManage ? null : _pickCurrency,
              ),
              const SizedBox(height: 12),
              if (_canManage)
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: disabled ? null : () => _save(false),
                    child: const Text('Guardar espacio'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Divider(height: 1),
        const SizedBox(height: 24),
        Text('Apariencia', style: Theme.of(context).textTheme.titleMedium),
        const Text('Preferencia local de este dispositivo.'),
        const SizedBox(height: 12),
        DropdownButtonFormField<ThemeMode>(
          initialValue: widget.theme.mode,
          decoration: const InputDecoration(labelText: 'Tema'),
          items: const [
            DropdownMenuItem(value: ThemeMode.system, child: Text('Sistema')),
            DropdownMenuItem(value: ThemeMode.light, child: Text('Claro')),
            DropdownMenuItem(value: ThemeMode.dark, child: Text('Oscuro')),
          ],
          onChanged: (value) {
            if (value != null) widget.theme.setMode(value);
          },
        ),
        const SizedBox(height: 24),
        // Cada una de estas secciones dibuja su propia línea de arriba, para que
        // no quede una línea suelta cuando la sección no se muestra.
        const BiometricSection(),
        const PrivacySection(),
      ],
    );
  }
}
