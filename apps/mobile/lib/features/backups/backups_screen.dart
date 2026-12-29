import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/title_bar.dart';
import '../../core/widgets/whole_words.dart';
import '../workspaces/finance_repository.dart';
import 'backup_files.dart';
import 'backup_repository.dart';
import 'backup_widgets.dart';
import 'import_backup_screen.dart';
import 'last_backup.dart';
import 'movements_sheet.dart';
import '../../core/widgets/pressable.dart';

/// «Respaldos»: arriba, cuándo se guardó la última copia y el botón para guardar
/// otra; debajo, llevarse los movimientos a Excel y traer un respaldo, que tiene su
/// propia pantalla. Quien solo mira el espacio puede guardar una copia, pero no
/// traerla. Al traer uno se cierra con [ImportedBackup].
class BackupsScreen extends StatefulWidget {
  const BackupsScreen({
    super.key,
    required this.workspace,
    required this.repository,
    required this.files,
    required this.usage,
    this.spaces = const [],
    this.onImportAttempt,
    this.clock,
  });
  final Workspace workspace;
  final BackupRepository repository;
  final BackupFiles files;
  final UsageStore usage;

  /// Los espacios que ya se tienen: para no proponer un nombre repetido y para
  /// decir en cuál está un respaldo que ya se trajo.
  final List<Workspace> spaces;

  /// Se confirmó una importación: aunque no llegue la respuesta, el espacio
  /// pudo crearse.
  final VoidCallback? onImportAttempt;
  final DateTime Function()? clock;

  @override
  State<BackupsScreen> createState() => _BackupsScreenState();
}

/// Qué se está sacando del espacio.
enum _Export { backup, sheet }

class _BackupsScreenState extends State<BackupsScreen> {
  _Export? _busy;
  bool _known = false;
  DateTime? _last;

  /// Lo que pasó con lo último que se pidió, junto a su botón.
  ({_Export of, String text, bool failed})? _outcome;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    widget.usage.lastBackup(widget.workspace.id).then((at) {
      if (mounted) {
        setState(() {
          _last ??= at;
          _known = true;
        });
      }
    });
  }

  Future<void> _export(_Export what) async {
    if (_busy != null) return;
    setState(() {
      _busy = what;
      _outcome = null;
    });
    void say(String text, {bool failed = false}) =>
        _outcome = (of: what, text: text, failed: failed);
    try {
      final Uint8List bytes = await widget.repository.export(
        widget.workspace.id,
      );
      // Se salió mientras se preparaba: no se guarda nada.
      if (!mounted) return;
      final now = _now;
      final saved = switch (what) {
        _Export.backup => await widget.files.save(backupFileName(now), bytes),
        _Export.sheet => await widget.files.save(
          sheetFileName(now),
          movementsSheet(bytes),
        ),
      };
      if (saved && what == _Export.backup) {
        await widget.usage.saveLastBackup(widget.workspace.id, now);
        if (mounted) _last = now;
      }
      say(switch ((what, saved)) {
        (_, false) =>
          'No se guardó porque cerraste la ventana sin elegir dónde.',
        (_Export.backup, true) =>
          'Respaldo guardado. Consérvalo en un lugar privado.',
        (_Export.sheet, true) => 'Listo. Ábrelo con Excel o Google Sheets.',
      });
    } catch (error) {
      say(
        error is ApiException
            ? error.message
            : 'No pudimos preparar el archivo. Inténtalo de nuevo.',
        failed: true,
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _import() async {
    final imported = await Navigator.of(context).push<ImportedBackup>(
      MaterialPageRoute(
        builder: (_) => PistoPage(
          child: ImportBackupScreen(
            workspace: widget.workspace,
            repository: widget.repository,
            files: widget.files,
            spaces: widget.spaces,
            onAttempt: widget.onImportAttempt,
            clock: widget.clock,
          ),
        ),
      ),
    );
    if (imported != null && mounted) Navigator.of(context).pop(imported);
  }

  @override
  Widget build(BuildContext context) {
    final outcome = _outcome;
    return PopScope(
      canPop: _busy == null,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        final navigator = Navigator.of(context);
        sayStillBusy(
          context,
          'Se está preparando el archivo.',
          leave: 'Salir sin guardar',
          onLeave: () {
            if (mounted) navigator.pop();
          },
        );
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          ScreenTitle(
            'Respaldos',
            subtitle: 'Espacio ${widget.workspace.name}',
          ),
          const SizedBox(height: 16),
          _BackupCard(
            last: _last,
            known: _known || _last != null,
            now: _now,
            busy: _busy == _Export.backup,
            outcome: outcome?.of == _Export.backup ? outcome : null,
            onSave: _busy == null ? () => _export(_Export.backup) : null,
          ),
          const SizedBox(height: 12),
          RowCard(
            children: [
              _ActionRow(
                icon: LucideIcons.sheet,
                title: 'Exportar a Excel',
                hint: 'Tus movimientos en una hoja (CSV).',
                busy: _busy == _Export.sheet,
                outcome: outcome?.of == _Export.sheet ? outcome : null,
                onTap: _busy == null ? () => _export(_Export.sheet) : null,
              ),
              if (widget.workspace.canWrite)
                _ActionRow(
                  icon: LucideIcons.folderInput,
                  title: 'Traer un respaldo',
                  hint: 'De Pisto o Money Manager, a un espacio nuevo.',
                  onTap: _busy == null ? _import : null,
                ),
              const BackupFold(
                icon: LucideIcons.info,
                title: 'Qué lleva un respaldo',
                children: [
                  BackupFact(
                    icon: LucideIcons.check,
                    text: 'Tus cuentas, categorías y movimientos, también los archivados y los anulados.',
                  ),
                  BackupFact(
                    icon: LucideIcons.minus,
                    text: 'No lleva contraseñas, permisos ni el historial de ediciones.',
                    muted: true,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Cuándo se guardó la última copia desde este teléfono, y guardar otra.
class _BackupCard extends StatelessWidget {
  const _BackupCard({
    required this.last,
    required this.known,
    required this.now,
    required this.busy,
    required this.outcome,
    required this.onSave,
  });
  final DateTime? last;
  final bool known, busy;
  final DateTime now;
  final ({_Export of, String text, bool failed})? outcome;
  final VoidCallback? onSave;

  (String, String) get _status {
    final at = last;
    if (at == null) {
      return known
          ? (
              'Aún no has guardado ninguno',
              'Un archivo con todo este espacio, por si cambias de teléfono.',
            )
          : ('Tu respaldo', 'Un archivo con todo este espacio.');
    }
    final when = lastBackupText(at, now).toLowerCase();
    return (
      'Tu último respaldo: $when',
      'Guardado desde este teléfono el ${formatDay(at, now: now)}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final old = backupIsOld(last, now);
    final (title, detail) = _status;
    final message = outcome;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Material(
      color: cardColor(context),
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  last == null
                      ? LucideIcons.archive
                      : old
                      ? LucideIcons.clockAlert
                      : LucideIcons.circleCheck,
                  size: 26,
                  color: old ? attentionColor(context) : scheme.onSurface,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WholeWords(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: old ? attentionColor(context) : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(detail, style: muted),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onSave,
              icon: const Icon(LucideIcons.download),
              label: Text(busy ? 'Preparando respaldo…' : 'Guardar respaldo'),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
            const SizedBox(height: 12),
            if (message != null)
              BackupNotice(message.text, failed: message.failed)
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      LucideIcons.lockOpen,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'No va cifrado. Guárdalo donde solo tú puedas abrirlo.',
                      style: muted,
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

/// Una acción de la lista: qué hace, en una línea, y cómo quedó.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.hint,
    required this.onTap,
    this.busy = false,
    this.outcome,
  });
  final IconData icon;
  final String title, hint;
  final VoidCallback? onTap;
  final bool busy;
  final ({_Export of, String text, bool failed})? outcome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final message = outcome;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Semantics(
            button: true,
            enabled: onTap != null,
            child: Sinks(
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 20, color: scheme.onSurface),
                      // A la misma distancia que la fila que se despliega.
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            WholeWords(
                              title,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              busy ? 'Preparando la hoja…' : hint,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (busy)
                        const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          LucideIcons.chevronRight,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: BackupNotice(message.text, failed: message.failed),
          ),
      ],
    );
  }
}
