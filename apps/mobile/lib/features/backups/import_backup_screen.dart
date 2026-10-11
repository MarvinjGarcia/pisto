import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/money_format.dart';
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
          Text(
            'Importar respaldo',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          const Text(
            'Acepta .mmbackup de Money Manager y .pisto.json de Pisto, hasta 8 MB. Primero analiza y revisa los saldos. La importación no sobrescribe tus espacios actuales.',
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _busy || !widget.workspace.canWrite ? null : _pick,
            icon: const Icon(Icons.folder_open),
            label: Text(
              _file == null ? 'Seleccionar archivo' : 'Cambiar archivo',
            ),
          ),
          if (_file != null) Text(_file!.name),
          if (_file != null && !_file!.native)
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
          if (_file?.native ?? false)
            const Text(
              'Pisto conserva las fechas exactas; no necesita ajuste de zona horaria.',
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
            const SizedBox(height: 16),
            Text('Vista previa', style: Theme.of(context).textTheme.titleLarge),
            Text(
              '${preview.accounts.length} cuentas · ${preview.categories.length} categorías · ${preview.movements} movimientos',
            ),
            if (preview.existingWorkspace != null)
              const Text(
                'Este respaldo ya se importó. Se abrirá su espacio sin duplicar datos.',
              ),
            for (final warning in preview.warnings)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('• $warning'),
              ),
            const SizedBox(height: 12),
            Text(
              'Saldos a restaurar',
              style: Theme.of(context).textTheme.titleMedium,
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
              icon: const Icon(Icons.file_download_outlined),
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
