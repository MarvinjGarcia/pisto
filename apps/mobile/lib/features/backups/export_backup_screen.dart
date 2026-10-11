import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../workspaces/finance_repository.dart';
import 'backup_files.dart';
import 'backup_repository.dart';

class ExportBackupScreen extends StatefulWidget {
  const ExportBackupScreen({
    super.key,
    required this.workspace,
    required this.repository,
    required this.files,
  });
  final Workspace workspace;
  final BackupRepository repository;
  final BackupFiles files;
  @override
  State<ExportBackupScreen> createState() => _ExportBackupScreenState();
}

class _ExportBackupScreenState extends State<ExportBackupScreen> {
  bool _busy = false;
  String? _message;
  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final bytes = await widget.repository.export(widget.workspace.id);
      if (!mounted) return;
      final date = DateTime.now().toUtc().toIso8601String().replaceAll(
        ':',
        '-',
      );
      final saved = await widget.files.save('pisto-$date.pisto.json', bytes);
      if (mounted) {
        setState(
          () => _message = saved
              ? 'Respaldo guardado. Consérvalo en un lugar privado.'
              : 'Exportación cancelada. No se guardó el archivo.',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = error is ApiException
              ? error.message
              : 'No pudimos exportar el respaldo. Intenta nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Exportar respaldo',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        Text(
          'Espacio: ${widget.workspace.name}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        const Text(
          'Guarda un .pisto.json con las cuentas, categorías y movimientos de este espacio, incluidos saldos iniciales, archivados y anulaciones. Puedes restaurarlo después en un espacio independiente de Pisto.',
        ),
        const SizedBox(height: 12),
        const Text(
          'No incluye usuarios, contraseñas, permisos ni historial de ediciones. No es compatible con Money Manager. El archivo contiene datos financieros privados y no está cifrado.',
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _busy ? null : _export,
          icon: const Icon(Icons.file_upload_outlined),
          label: Text(
            _busy ? 'Preparando respaldo…' : 'Exportar y guardar archivo',
          ),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(16),
            child: LinearProgressIndicator(),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Semantics(liveRegion: true, child: Text(_message!)),
          ),
      ],
    ),
  );
}
