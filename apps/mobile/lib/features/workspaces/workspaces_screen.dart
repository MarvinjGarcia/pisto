import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/operation_id.dart';
import '../../core/auth/workspace_protection.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/picker_field.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/searchable_picker.dart';
import '../../core/widgets/title_bar.dart';
import 'finance_repository.dart';
import 'workspace_repository.dart';

class WorkspacesScreen extends StatefulWidget {
  const WorkspacesScreen({
    super.key,
    required this.finance,
    required this.repository,
    required this.active,
    this.createInitially = false,
    this.protection,
  });
  final FinanceRepository finance;
  final WorkspaceRepository repository;
  final String? active;
  final bool createInitially;
  final WorkspaceProtection? protection;
  @override
  State<WorkspacesScreen> createState() => _WorkspacesScreenState();
}

class _WorkspacesScreenState extends State<WorkspacesScreen> {
  List<Workspace> _spaces = [];
  bool _loading = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    widget.protection?.addListener(_protectionChanged);
    _load();
    if (widget.createInitially) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _edit();
      });
    }
  }

  void _protectionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.protection?.removeListener(_protectionChanged);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final spaces = await widget.finance.workspaces();
      if (mounted) {
        setState(() {
          _spaces = spaces;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'No pudimos cargar tus espacios.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Workspace? space]) async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            _WorkspaceForm(repository: widget.repository, workspace: space),
      ),
    );
    if (!mounted) return;
    if (result != null && space == null) {
      Navigator.pop(context, result);
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    // Barra de volver que, al desplazarse, repite el título en pequeño.
    return PistoPage(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          // Título a la izquierda y «+» redondo a la derecha, como en Cuentas y
          // Categorías, en lugar de una barra amarilla de ancho completo.
          ScreenTitle(
            'Espacios',
            subtitle: 'Cada espacio mantiene sus cuentas, categorías y movimientos separados.',
            trailing: IconButton.filled(
              tooltip: 'Crear espacio',
              onPressed: () => _edit(),
              icon: const Icon(LucideIcons.plus),
            ),
          ),
          const SizedBox(height: 20),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(_error!),
            TextButton(onPressed: _load, child: const Text('Reintentar')),
          ],
          // Cada espacio en su tarjeta blanca, con su candado dentro.
          for (final space in _spaces)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SpaceCard(
                children: [
                  _SpaceRow(
                    space: space,
                    active: space.id == widget.active,
                    onOpen: () => Navigator.pop(context, space.id),
                    onEdit: () => _edit(space),
                    protected:
                        widget.protection?.isProtected(space.id) ?? false,
                  ),
                  if (widget.protection != null) ...[
                    const Divider(height: 1),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
                      title: const Text('Proteger este espacio'),
                      subtitle: const Text(
                        'Pide huella o bloqueo del teléfono al entrar. Solo para tu usuario en este dispositivo.',
                      ),
                      value: widget.protection!.isProtected(space.id),
                      onChanged:
                          !widget.protection!.ready || widget.protection!.busy
                          ? null
                          : (value) => widget.protection!.setProtected(
                              space.id,
                              value,
                            ),
                    ),
                  ],
                ],
              ),
            ),
          if (widget.protection?.message != null)
            Text(
              widget.protection!.message!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (!_loading && _error == null && _spaces.isEmpty)
            const _SpaceNote(
              icon: LucideIcons.layers,
              text: 'Todavía no tienes espacios. Crea el primero para empezar a organizar tu pisto.',
            ),
        ],
      ),
    );
  }
}

/// La tarjeta blanca de un espacio, como los módulos de Más.
class _SpaceCard extends StatelessWidget {
  const _SpaceCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      // Material, no caja: las filas tocables pintan su tinta encima.
      color: theme.brightness == Brightness.dark
          ? scheme.surfaceContainerHigh
          : scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

/// Un espacio en una fila: icono, nombre y rol, la marca de «activo» en tinta
/// (como la pestaña activa de la barra) y sus acciones como botones de texto
/// debajo.
class _SpaceRow extends StatelessWidget {
  const _SpaceRow({
    required this.space,
    required this.active,
    required this.onOpen,
    required this.onEdit,
    this.protected = false,
  });
  final Workspace space;
  final bool active;
  final bool protected;
  final VoidCallback onOpen, onEdit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = Theme.of(context).colorScheme;
    final canEdit = ['owner', 'admin'].contains(space.role);
    // Con letra grande la marca no cabe junto al nombre: baja debajo de él.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.onSurface,
        borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
      ),
      child: Text(
        'Espacio activo',
        style: theme.textTheme.labelMedium?.copyWith(color: colors.surface),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: active
                      ? colors.onSurface
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
                ),
                child: Icon(
                  protected ? LucideIcons.lock : LucideIcons.layers,
                  color: active ? colors.surface : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      space.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${space.currency} · ${workspaceRole(space.role)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (active && large)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: badge,
                      ),
                  ],
                ),
              ),
              if (active && !large) ...[const SizedBox(width: 8), badge],
            ],
          ),
          if (!active || canEdit)
            // Alineadas con el nombre: 44 del icono + 12 de hueco, menos el
            // relleno propio del botón de texto.
            Padding(
              padding: const EdgeInsets.only(left: 44, top: 4),
              child: Wrap(
                spacing: 4,
                children: [
                  if (!active)
                    TextButton.icon(
                      onPressed: onOpen,
                      icon: const Icon(LucideIcons.arrowRight, size: 18),
                      label: const Text('Abrir espacio'),
                    ),
                  if (canEdit)
                    TextButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(LucideIcons.pencil, size: 18),
                      label: const Text('Editar'),
                    ),
                ],
              ),
            ),
          if (active && !canEdit)
            Padding(
              padding: const EdgeInsets.only(left: 56, top: 8),
              child: Text(
                'Estás usando este espacio',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpaceNote extends StatelessWidget {
  const _SpaceNote({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}

String workspaceRole(String role) =>
    const {
      'owner': 'Propietario',
      'admin': 'Administrador',
      'member': 'Miembro',
      'viewer': 'Solo lectura',
    }[role] ??
    role;

class _WorkspaceForm extends StatefulWidget {
  const _WorkspaceForm({required this.repository, this.workspace});
  final WorkspaceRepository repository;
  final Workspace? workspace;
  @override
  State<_WorkspaceForm> createState() => _WorkspaceFormState();
}

class _WorkspaceFormState extends State<_WorkspaceForm> {
  late final _name = TextEditingController(text: widget.workspace?.name ?? '');
  late String _currency = widget.workspace?.currency ?? 'HNL';
  late final String _operation = operationId();
  final _form = GlobalKey<FormState>();
  bool _defaults = true, _busy = false, _dirty = false, _attempted = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickCurrency() async {
    final known = currencyCatalog.any((currency) => currency.code == _currency);
    final code = await showSearchablePicker<String>(
      context,
      title: 'Moneda base',
      searchLabel: 'Buscar moneda',
      selected: _currency,
      items: [
        if (!known)
          PickerItem(
            value: _currency,
            title: _currency,
            subtitle: 'Moneda actual',
          ),
        for (final currency in currencyCatalog)
          PickerItem(
            value: currency.code,
            title: '${currency.code} · ${currency.name}',
          ),
      ],
    );
    if (code != null && code != _currency && mounted) {
      setState(() {
        _currency = code;
        _dirty = true;
      });
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _attempted = true;
    });
    try {
      final space = widget.workspace;
      String id;
      if (space == null) {
        id = (await widget.repository.create(
          _operation,
          _name.text.trim(),
          _currency,
          _defaults,
        )).id;
      } else {
        await widget.repository.update(space.id, _name.text.trim(), _currency);
        id = space.id;
      }
      if (mounted) {
        setState(() => _dirty = false);
        Navigator.pop(context, id);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is ApiException
              ? error.message
              : 'No pudimos guardar el espacio.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _back() async {
    if (_busy) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Descartar cambios?'),
        content: const Text(
          'Los datos sin guardar se perderán. Si ya intentaste guardar, revisa la lista antes de crear otro espacio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuar editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) {
      setState(() => _dirty = false);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.workspace == null ? 'Crear espacio' : 'Editar espacio',
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _SpaceNote(
                icon: LucideIcons.layers,
                text: widget.workspace == null
                    ? 'Dale un nombre a tu espacio. Puedes separar tus gastos personales, un viaje o cualquier otro proyecto.'
                    : 'Actualiza los datos de este espacio. Tus cuentas y movimientos se mantienen.',
              ),
              const SizedBox(height: 24),
              Text(
                'Datos del espacio',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                enabled: !_busy && !_attempted,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Nombre del espacio',
                  hintText: 'Por ejemplo, Personal o Viaje',
                  prefixIcon: Icon(LucideIcons.layers),
                ),
                onChanged: (_) => setState(() => _dirty = true),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Escribe un nombre' : null,
              ),
              const SizedBox(height: 12),
              // Todas las monedas, buscables por código o por nombre (sin
              // tildes): antes solo se ofrecían HNL, USD y EUR.
              PickerField(
                label: 'Moneda base',
                value: '$_currency · ${currencyName(_currency)}',
                onTap: _busy || _attempted ? null : _pickCurrency,
              ),
              const SizedBox(height: 16),
              const _SpaceNote(
                icon: LucideIcons.info,
                text: 'La moneda base no convierte automáticamente los saldos de tus cuentas.',
              ),
              if (widget.workspace == null) ...[
                const SizedBox(height: 24),
                Text(
                  'Empieza con lo básico',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: _defaults,
                  onChanged: _busy || _attempted
                      ? null
                      : (v) => setState(() {
                          _defaults = v ?? true;
                          _dirty = true;
                        }),
                  title: const Text('Incluir categorías predeterminadas'),
                  subtitle: const Text(
                    'Una selección de categorías de ingresos y gastos, lista para usar.',
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 12),
                const _SpaceNote(
                  icon: LucideIcons.user,
                  text: 'Serás propietario. No se crean cuentas ni movimientos de ejemplo.',
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(_error!),
                ),
              if (_error != null)
                const Text(
                  'Reintentar con los mismos datos no duplica el espacio. Para cambiar los datos, vuelve a la lista y comprueba si se creó.',
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(
                  _busy
                      ? 'Guardando…'
                      : _error != null
                      ? 'Reintentar'
                      : 'Guardar espacio',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
