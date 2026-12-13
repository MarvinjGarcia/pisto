import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/widgets/screen_title.dart';
import 'backup_widgets.dart';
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
        const ScreenTitle('Exportar respaldo'),
        const SizedBox(height: 16),
        // El archivo que te vas a llevar, como objeto.
        BackupFileTile(
          name: 'Respaldo de ${widget.workspace.name}',
          detail:
              'Archivo .pisto.json · se restaura en un espacio nuevo de Pisto',
        ),
        const SizedBox(height: 20),
        Text('Incluye', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        const BackupFact(
          icon: LucideIcons.check,
          text: 'Cuentas, con sus saldos iniciales',
        ),
        const BackupFact(icon: LucideIcons.check, text: 'Categorías'),
        const BackupFact(
          icon: LucideIcons.check,
          text: 'Movimientos, también los archivados y las anulaciones',
        ),
        const SizedBox(height: 14),
        Text('No incluye', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        const BackupFact(
          icon: LucideIcons.minus,
          text: 'Usuarios, contraseñas ni permisos',
          muted: true,
        ),
        const BackupFact(
          icon: LucideIcons.minus,
          text: 'Historial de ediciones',
          muted: true,
        ),
        const BackupFact(
          icon: LucideIcons.minus,
          text: 'Compatibilidad con Money Manager',
          muted: true,
        ),
        const SizedBox(height: 18),
        const BackupCallout(
          icon: LucideIcons.lockOpen,
          title: 'El archivo no está cifrado',
          message: 'Contiene tus datos financieros privados. Guárdalo en un lugar donde solo tú puedas abrirlo.',
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _busy ? null : _export,
          icon: const Icon(LucideIcons.upload),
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
