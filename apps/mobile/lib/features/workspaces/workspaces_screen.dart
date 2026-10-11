import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/operation_id.dart';
import '../../core/theme/tokens.g.dart';
import 'finance_repository.dart';
import 'workspace_repository.dart';

class WorkspacesScreen extends StatefulWidget {
  const WorkspacesScreen({
    super.key,
    required this.finance,
    required this.repository,
    required this.active,
    this.createInitially = false,
  });
  final FinanceRepository finance;
  final WorkspaceRepository repository;
  final String? active;
  final bool createInitially;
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
    _load();
    if (widget.createInitially) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _edit();
      });
    }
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Espacios')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Cada espacio mantiene sus cuentas, categorías y movimientos separados.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            label: const Text('Crear espacio'),
          ),
          const SizedBox(height: 24),
          if (_spaces.isNotEmpty) ...[
            Text('Tus espacios', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
          ],
          if (_loading) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(_error!),
            TextButton(onPressed: _load, child: const Text('Reintentar')),
          ],
          for (final space in _spaces)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _SpaceCard(
                space: space,
                active: space.id == widget.active,
                onOpen: () => Navigator.pop(context, space.id),
                onEdit: () => _edit(space),
              ),
            ),
          if (!_loading && _error == null && _spaces.isEmpty)
            const _SpaceNote(
              icon: Icons.layers_outlined,
              text: 'Todavía no tienes espacios. Crea el primero para empezar a organizar tu pisto.',
            ),
        ],
      ),
    ),
  );
}

class _SpaceCard extends StatelessWidget {
  const _SpaceCard({
    required this.space,
    required this.active,
    required this.onOpen,
    required this.onEdit,
  });
  final Workspace space;
  final bool active;
  final VoidCallback onOpen, onEdit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
        side: BorderSide(
          color: active ? colors.tertiary : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: active
                        ? colors.primaryContainer
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
                  ),
                  child: Icon(
                    Icons.layers_outlined,
                    color: active ? colors.tertiary : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(space.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        '${space.currency} · ${workspaceRole(space.role)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (active) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(PistoTokens.radiusSm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 16,
                      color: colors.tertiary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Espacio activo',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.tertiary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Divider(height: 1, color: colors.outlineVariant),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (!active)
                  OutlinedButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text('Abrir espacio'),
                  ),
                if (['owner', 'admin'].contains(space.role))
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Editar'),
                  ),
                if (active && !['owner', 'admin'].contains(space.role))
                  Text(
                    'Estás usando este espacio',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ],
        ),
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
                icon: Icons.layers_outlined,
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
                  prefixIcon: Icon(Icons.layers_outlined),
                ),
                onChanged: (_) => setState(() => _dirty = true),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Escribe un nombre' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'Moneda base'),
                items: {'HNL', 'USD', 'EUR', _currency}
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: _busy || _attempted
                    ? null
                    : (c) {
                        if (c != null) {
                          setState(() {
                            _currency = c;
                            _dirty = true;
                          });
                        }
                      },
              ),
              const SizedBox(height: 16),
              const _SpaceNote(
                icon: Icons.info_outline,
                text: 'La moneda base no convierte automáticamente los saldos de tus cuentas.',
              ),
              if (widget.workspace == null) ...[
                const SizedBox(height: 24),
                Text(
                  'Empieza con lo básico',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 12),
                Card(
                  child: CheckboxListTile(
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
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const _SpaceNote(
                  icon: Icons.person_outline,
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
