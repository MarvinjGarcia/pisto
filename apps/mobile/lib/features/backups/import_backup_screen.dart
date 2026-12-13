import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/money_format.dart';
import '../../core/widgets/screen_title.dart';
import 'backup_widgets.dart';
import '../movements/movement_repository.dart' show movementNames;
import '../workspaces/finance_repository.dart';
import 'backup_files.dart';
import 'backup_repository.dart';

class ImportBackupScreen extends StatefulWidget {
  const ImportBackupScreen({
    super.key,
    required this.workspace,
    required this.repository,
    required this.files,
  });
  final Workspace workspace;
  final BackupRepository repository;
  final BackupFiles files;
  @override
  State<ImportBackupScreen> createState() => _ImportBackupScreenState();
}

class _ImportBackupScreenState extends State<ImportBackupScreen> {
  final _name = TextEditingController(text: 'Respaldo personal');
  BackupFile? _file;
  BackupPreview? _preview;
  String _offset = '-06:00';
  String? _error, _attemptName;
  bool _busy = false, _accepted = false;
  bool get _expired =>
      _preview != null && DateTime.now().isAfter(_preview!.expires);
  void _invalidate() {
    _preview = null;
    _accepted = false;
    _attemptName = null;
    _error = null;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _message(Object error) => error is ApiException
      ? error.message
      : error is FormatException
      ? error.message
      : 'No pudimos procesar el respaldo. Intenta nuevamente.';
  String _sampleAmount(Map<String, dynamic> movement, BackupPreview preview) {
    final account = preview.accounts
        .where((a) => a['id'] == movement['accountId'])
        .firstOrNull;
    if (account == null) return '';
    return '${account['name']} · ${formatAmount(BigInt.parse(movement['amountMinor'] as String), account['currency'] as String)}';
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await widget.files.pick();
      if (!mounted || file == null) return;
      if (file.bytes.isEmpty ||
          file.bytes.length > maxBackupBytes ||
          (!file.native && !file.name.toLowerCase().endsWith('.mmbackup'))) {
        throw const FormatException(
          'Selecciona un .mmbackup o .pisto.json de hasta 8 MB.',
        );
      }
      setState(() {
        _invalidate();
        _file = file;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _inspect() async {
    if (_busy || _file == null || !widget.workspace.canWrite) return;
    setState(() {
      _busy = true;
      _invalidate();
    });
    try {
      final preview = await widget.repository.preview(
        widget.workspace.id,
        _file!,
        _offset,
      );
      if (mounted) setState(() => _preview = preview);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    if (_busy || !_accepted || _preview == null || !widget.workspace.canWrite) {
      return;
    }
    if (_expired) {
      setState(
        () => _error = 'La vista previa caducó. Analiza el archivo nuevamente.',
      );
      return;
    }
    final name = _attemptName ?? _name.text.trim();
    if (name.isEmpty || name.length > 100) {
      setState(() => _error = 'Escribe un nombre de 1 a 100 caracteres.');
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Importar el respaldo?'),
        content: const Text(
          'Se creará un espacio independiente. Tus espacios actuales no se modificarán. Si ya se importó este archivo, se abrirá el espacio existente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Importar'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _attemptName = name;
    });
    try {
      final workspace = await widget.repository.confirm(
        widget.workspace.id,
        _preview!.id,
        name,
      );
      if (mounted) Navigator.of(context).pop(workspace);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return PopScope(
      canPop: !_busy,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const ScreenTitle('Importar respaldo'),
          const SizedBox(height: 8),
          Text(
            'Se crea un espacio nuevo: tus espacios actuales no se tocan.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          const BackupStep(number: 1, title: 'Elige el archivo'),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 36),
            child: Text(
              '.pisto.json de Pisto o .mmbackup de Money Manager, hasta 8 MB.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_file != null) ...[
            BackupFileTile(
              name: _file!.name,
              detail: _file!.native
                  ? 'Respaldo de Pisto · conserva las fechas exactas'
                  : 'Respaldo de Money Manager',
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            onPressed: _busy || !widget.workspace.canWrite ? null : _pick,
            icon: const Icon(LucideIcons.folderOpen),
            label: Text(
              _file == null ? 'Seleccionar archivo' : 'Cambiar archivo',
            ),
          ),
          if (_file != null && !_file!.native) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _offset,
              decoration: const InputDecoration(
                labelText: 'Zona de las fechas del respaldo',
              ),
              items: const [
                DropdownMenuItem(
                  value: '-06:00',
                  child: Text('Honduras (UTC−06:00)'),
                ),
                DropdownMenuItem(value: '+00:00', child: Text('UTC')),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() {
                          _offset = value;
                          _invalidate();
                        });
                      }
                    },
            ),
          ],
          const SizedBox(height: 24),
          BackupStep(
            number: 2,
            title: 'Analiza sin importar',
            active: _file != null,
          ),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: _file == null || _busy || !widget.workspace.canWrite
                ? null
                : _inspect,
            child: const Text('Analizar sin importar'),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          if (preview != null) ...[
            const SizedBox(height: 24),
            const BackupStep(number: 3, title: 'Revisa y confirma'),
            const SizedBox(height: 12),
            // Lo que trae el respaldo, en tres cifras.
            Semantics(
              label:
                  '${preview.accounts.length} cuentas · ${preview.categories.length} categorías · ${preview.movements} movimientos',
              excludeSemantics: true,
              child: Row(
                children: [
                  for (final (index, (count, label)) in [
                    (preview.accounts.length, 'cuentas'),
                    (preview.categories.length, 'categorías'),
                    (preview.movements, 'movimientos'),
                  ].indexed) ...[
                    if (index > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _Count(count: count, label: label),
                    ),
                  ],
                ],
              ),
            ),
            if (preview.existingWorkspace != null) ...[
              const SizedBox(height: 12),
              BackupCallout(
                icon: LucideIcons.info,
                title: 'Este respaldo ya se importó',
                message: 'Se abrirá su espacio sin duplicar datos.',
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ],
            if (preview.warnings.isNotEmpty) ...[
              const SizedBox(height: 12),
              BackupCallout(
                icon: LucideIcons.triangleAlert,
                title: preview.warnings.length == 1
                    ? '1 advertencia'
                    : '${preview.warnings.length} advertencias',
                message: preview.warnings.join('\n'),
                color: Theme.of(context).colorScheme.tertiary,
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Saldos a restaurar',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final account in preview.accounts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(account['name'] as String),
                subtitle: Text(
                  '${account['currency']}${account['archived'] == true ? ' · Archivada' : ''}',
                ),
                trailing: Text(
                  formatAmount(
                    BigInt.parse(account['expectedMinor'] as String),
                    account['currency'] as String,
                  ),
                ),
              ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text('Categorías'),
              children: [
                for (final category in preview.categories)
                  ListTile(
                    title: Text(category['name'] as String),
                    subtitle: Text(
                      '${category['kind'] == 'income' ? 'Ingreso' : 'Gasto'}${category['archived'] == true ? ' · Archivada' : ''}',
                    ),
                  ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text('Ejemplos de movimientos'),
              children: [
                for (final movement in preview.samples)
                  ListTile(
                    title: Text(
                      movement['kind'] == 'opening_balance'
                          ? 'Saldo inicial'
                          : movementNames[movement['kind']] ?? 'Movimiento',
                    ),
                    subtitle: Text(
                      '${_sampleAmount(movement, preview)}\n${movement['occurredAt']}\n${movement['note']}${movement['cancelled'] == true ? '\nAnulado' : ''}',
                    ),
                  ),
              ],
            ),
            TextField(
              controller: _name,
              enabled: !_busy && _attemptName == null,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Nombre del espacio nuevo',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _accepted,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _accepted = value ?? false),
              title: const Text('Revisé los saldos y las advertencias'),
            ),
            FilledButton.icon(
              onPressed: _busy || !_accepted || !widget.workspace.canWrite
                  ? null
                  : _confirm,
              icon: const Icon(LucideIcons.download),
              label: Text(
                _attemptName == null
                    ? 'Confirmar importación'
                    : 'Reintentar confirmación',
              ),
            ),
            if (_attemptName != null)
              const Text(
                'Si se perdió la respuesta, reintentar este mismo respaldo es seguro: no duplica la importación.',
              ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// Una cifra del resumen del respaldo: el número grande y qué cuenta.
class _Count extends StatelessWidget {
  const _Count({required this.count, required this.label});
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$count',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
