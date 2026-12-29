import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/privacy.dart';
import '../../core/widgets/pill_segments.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/whole_words.dart';
import '../movements/movement_repository.dart' show movementNames;
import '../workspaces/finance_repository.dart';
import 'backup_files.dart';
import 'backup_repository.dart';
import 'backup_widgets.dart';

/// «Traer un respaldo» a un espacio nuevo. Se elige el archivo, se analiza solo, se
/// mira qué trae y se crea el espacio: nada se guarda hasta ese último toque. El
/// botón, el avance y lo que falle van abajo, siempre a la vista.
///
/// Se cierra con [ImportedBackup].
class ImportBackupScreen extends StatefulWidget {
  const ImportBackupScreen({
    super.key,
    required this.workspace,
    required this.repository,
    required this.files,
    this.spaces = const [],
    this.onAttempt,
    this.clock,
  });
  final Workspace workspace;
  final BackupRepository repository;
  final BackupFiles files;
  final List<Workspace> spaces;

  /// Se confirmó: aunque no llegue la respuesta, el espacio pudo crearse.
  final VoidCallback? onAttempt;
  final DateTime Function()? clock;

  @override
  State<ImportBackupScreen> createState() => _ImportBackupScreenState();
}

enum _Step { picking, reading, creating }

class _ImportBackupScreenState extends State<ImportBackupScreen> {
  final _name = TextEditingController();
  BackupFile? _file;
  BackupPreview? _preview;
  String _offset = '-06:00';
  String? _error;
  _Step? _busy;

  /// Se pidió crear y no se supo si se creó: el nombre ya no se cambia, porque el
  /// espacio podría existir con él.
  bool _unsure = false;

  /// Con los importes ocultos, se pidió verlos para revisar este respaldo.
  bool _reveal = false;

  /// Todas las cuentas, no solo las primeras.
  bool _all = false;
  static const _few = 4;

  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _message(Object error) => switch (error) {
    ApiException(:final message) => message,
    FormatException(:final message) => message,
    _ => 'No pudimos procesar el respaldo. Intenta nuevamente.',
  };

  /// El nombre que tenía el espacio. Si ya hay uno que se llama igual, se dice que
  /// este es el del respaldo: dos «Personal» no se distinguen.
  String _suggest(BackupFile file) {
    final name = file.spaceName ?? (file.native ? 'Respaldo' : 'Money Manager');
    bool taken(String name) => widget.spaces.any(
      (space) => space.name.trim().toLowerCase() == name.toLowerCase(),
    );
    String fit(String name, String tail) => name.length + tail.length <= 100
        ? '$name$tail'
        : '${name.substring(0, 100 - tail.length)}$tail';
    if (!taken(name)) return fit(name, '');
    var option = fit(name, ' (respaldo)');
    for (var i = 2; taken(option); i++) {
      option = fit(name, ' (respaldo $i)');
    }
    return option;
  }

  Future<void> _pick() async {
    if (_busy != null) return;
    setState(() {
      _busy = _Step.picking;
      _error = null;
    });
    BackupFile? file;
    String? failed;
    try {
      file = await widget.files.pick();
      if (file != null &&
          (file.bytes.isEmpty ||
              file.bytes.length > maxBackupBytes ||
              (!file.native &&
                  !file.name.toLowerCase().endsWith('.mmbackup')))) {
        file = null;
        failed = 'Elige un .pisto.json o un .mmbackup de hasta 8 MB.';
      }
    } catch (error) {
      failed = _message(error);
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _error = failed;
      if (file == null) return;
      _file = file;
      _preview = null;
      _unsure = false;
      _reveal = false;
      _all = false;
      _name.text = _suggest(file);
    });
    if (file != null) await _read();
  }

  Future<void> _read() async {
    final file = _file;
    if (_busy != null || file == null) return;
    setState(() {
      _busy = _Step.reading;
      _error = null;
      _preview = null;
    });
    try {
      final preview = await widget.repository.preview(
        widget.workspace.id,
        file,
        _offset,
      );
      if (mounted) setState(() => _preview = preview);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Crea el espacio. La revisión vive poco en el servidor: si ya no está, se vuelve
  /// a analizar el mismo archivo y se sigue, sin que haya que repetir nada.
  Future<ImportedBackup> _import(String name) async {
    Future<BackupPreview> again() async {
      final fresh = await widget.repository.preview(
        widget.workspace.id,
        _file!,
        _offset,
      );
      _preview = fresh;
      return fresh;
    }

    var preview = _preview!;
    var renewed = false;
    if (preview.expired(_now)) {
      preview = await again();
      renewed = true;
    }
    while (true) {
      // Un intento anterior sí llegó: su espacio ya está.
      if (preview.existingWorkspace case final id?) return ImportedBackup(id);
      try {
        return ImportedBackup(
          await widget.repository.confirm(
            widget.workspace.id,
            preview.id,
            name,
          ),
        );
      } catch (error) {
        if (renewed || !previewGone(error)) rethrow;
        preview = await again();
        renewed = true;
      }
    }
  }

  Future<void> _create() async {
    final preview = _preview;
    if (_busy != null || preview == null) return;
    if (preview.existingWorkspace case final id? when !_unsure) {
      Navigator.of(context).pop(ImportedBackup(id, existed: true));
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 100) {
      setState(() => _error = 'Escribe un nombre de 1 a 100 caracteres.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = _Step.creating;
      _error = null;
    });
    widget.onAttempt?.call();
    try {
      final imported = await _import(name);
      if (mounted) Navigator.of(context).pop(imported);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = null;
        if (outcomeUnknown(error)) {
          _unsure = true;
          _error =
              'No llegó la respuesta. Vuelve a intentarlo: no se duplica nada.';
        } else {
          _error = _message(error);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = _file, preview = _preview;
    final existing = preview?.existingWorkspace != null && !_unsure;
    return PopScope(
      canPop: _busy != _Step.creating,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) {
          sayStillBusy(
            context,
            'Se está creando tu espacio. Espera un momento.',
          );
        }
      },
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ScreenTitle('Traer un respaldo'),
                  const SizedBox(height: 16),
                  if (file == null)
                    const _Start()
                  else ...[
                    _FileLine(
                      file: file,
                      onChange: _busy == null ? _pick : null,
                    ),
                    if (!file.native) ...[
                      const SizedBox(height: 14),
                      _Zone(
                        offset: _offset,
                        onChanged: _busy != null || _unsure
                            ? null
                            : (offset) {
                                if (offset == _offset) return;
                                setState(() => _offset = offset);
                                _read();
                              },
                      ),
                    ],
                  ],
                  if (preview != null) ...[
                    const SizedBox(height: 18),
                    if (existing)
                      _AlreadyHere(name: _spaceName(preview))
                    else
                      ..._review(context, preview),
                  ],
                ],
              ),
            ),
          ),
          _bottom(context, existing: existing),
        ],
      ),
    );
  }

  String? _spaceName(BackupPreview preview) => widget.spaces
      .where((space) => space.id == preview.existingWorkspace)
      .firstOrNull
      ?.name;

  List<Widget> _review(BuildContext context, BackupPreview preview) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final hidden = privacy.hideTotals || privacy.hideAmounts;
    final accounts = preview.accounts;
    // Una sola más no merece un botón.
    final folded = !_all && accounts.length > _few + 1;
    // Con espacio duro: el número no se queda solo al final de la línea.
    String counted(int count, String one, String many) =>
        '${formatCount(count)}\u00A0${count == 1 ? one : many}';
    return [
      TextField(
        controller: _name,
        enabled: _busy == null && !_unsure,
        maxLength: 100,
        decoration: const InputDecoration(
          labelText: 'Se creará el espacio',
          counterText: '',
        ),
      ),
      const SizedBox(height: 14),
      Text(
        [
          counted(accounts.length, 'cuenta', 'cuentas'),
          counted(preview.categories.length, 'categoría', 'categorías'),
          counted(preview.movements, 'movimiento', 'movimientos'),
        ].join(' · '),
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      if (accounts.isNotEmpty) ...[
        const SizedBox(height: 10),
        Material(
          color: cardColor(context),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Hay que poder revisarlos antes de crear nada: se enseñan solo
                // aquí, sin cambiar la preferencia.
                if (hidden)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _reveal ? 'Importes a la vista' : 'Importes ocultos',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => _reveal = !_reveal),
                        icon: Icon(
                          _reveal ? LucideIcons.eyeOff : LucideIcons.eye,
                          size: 18,
                        ),
                        label: Text(_reveal ? 'Ocultar' : 'Mostrar'),
                      ),
                    ],
                  ),
                for (final account in folded ? accounts.take(_few) : accounts)
                  _Pair(
                    name: account['name'] as String,
                    tag: account['archived'] == true ? 'Archivada' : null,
                    amount: _amount(
                      account['expectedMinor'] as String,
                      account['currency'] as String,
                      hidden: privacy.hideTotals,
                    ),
                  ),
                if (folded)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => setState(() => _all = true),
                      child: Text('Ver las ${accounts.length} cuentas'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
      const SizedBox(height: 12),
      RowCard(
        children: [
          if (preview.warnings.isNotEmpty)
            BackupFold(
              icon: LucideIcons.triangleAlert,
              color: attentionColor(context),
              title: preview.warnings.length == 1
                  ? '1 aviso antes de crear'
                  : '${preview.warnings.length} avisos antes de crear',
              // Los de otra app cambian cómo se leen las cifras: van a la vista.
              open: !_file!.native,
              children: [
                for (final warning in preview.warnings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(warning, style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          if (preview.categories.isNotEmpty)
            BackupFold(
              icon: LucideIcons.shapes,
              title: 'Categorías',
              children: [
                for (final category in preview.categories)
                  _Pair(
                    name: category['name'] as String,
                    tag: category['archived'] == true ? 'Archivada' : null,
                    amount: category['kind'] == 'income' ? 'Ingreso' : 'Gasto',
                  ),
              ],
            ),
          if (preview.samples.isNotEmpty)
            BackupFold(
              icon: LucideIcons.list,
              title: 'Ejemplos de movimientos',
              children: [
                for (final movement in preview.samples)
                  _sample(privacy, movement, preview),
              ],
            ),
        ],
      ),
    ];
  }

  String _amount(String minor, String currency, {required bool hidden}) =>
      hidden && !_reveal
      ? maskedAmount
      : formatAmount(BigInt.parse(minor), currency);

  Widget _sample(
    PrivacyController privacy,
    Map<String, dynamic> movement,
    BackupPreview preview,
  ) {
    final account = preview.accounts
        .where((a) => a['id'] == movement['accountId'])
        .firstOrNull;
    final date = DateTime.tryParse('${movement['occurredAt']}');
    final note = (movement['note'] as String? ?? '').trim();
    return _Pair(
      name: movementNames[movement['kind']] ?? 'Movimiento',
      tag: movement['cancelled'] == true ? 'Anulado' : null,
      detail: [
        ?account?['name'] as String?,
        if (date != null) formatDateTime(date.toLocal()),
        if (note.isNotEmpty) note,
      ].join('\n'),
      amount: account == null
          ? ''
          : _amount(
              movement['amountMinor'] as String,
              account['currency'] as String,
              hidden: privacy.hideAmounts,
            ),
    );
  }

  /// Lo que se puede hacer ahora, con su avance o su error justo encima.
  Widget _bottom(BuildContext context, {required bool existing}) {
    final theme = Theme.of(context);
    final preview = _preview, error = _error, busy = _busy;
    final name = preview == null ? null : _spaceName(preview);
    final (String label, VoidCallback? onTap) = switch ((_file, preview)) {
      (null, _) => ('Elegir archivo', _pick),
      (_, null) =>
        busy == _Step.reading
            ? ('Analizando…', null)
            : ('Analizar otra vez', _read),
      _ when existing => (
        name == null ? 'Abrir su espacio' : 'Abrir «$name»',
        _create,
      ),
      _ when _unsure => ('Intentar otra vez', _create),
      _ => ('Crear espacio', _create),
    };
    final hint = busy == _Step.reading
        ? 'Se está leyendo el archivo. Todavía no se guarda nada.'
        : busy == _Step.creating
        ? 'Creando el espacio…'
        : preview != null && !existing
        ? 'Tus espacios actuales no se tocan.'
        : null;
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (busy == _Step.reading || busy == _Step.creating) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 10),
              ],
              if (error != null) ...[
                BackupNotice(error, failed: true),
                const SizedBox(height: 10),
              ] else if (hint != null) ...[
                Semantics(
                  liveRegion: busy != null,
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              FilledButton(
                onPressed: busy == null ? onTap : null,
                child: Text(label, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Antes de elegir: qué archivos valen y qué va a pasar.
class _Start extends StatelessWidget {
  const _Start();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BackupFact(
        icon: LucideIcons.fileText,
        text: 'Un .pisto.json guardado aquí, o un .mmbackup de Money Manager. Hasta 8 MB.',
      ),
      BackupFact(
        icon: LucideIcons.eye,
        text: 'Verás qué trae antes de guardar nada.',
      ),
      BackupFact(
        icon: LucideIcons.layers,
        text: 'Va a un espacio nuevo: los que ya tienes no se tocan.',
      ),
    ],
  );
}

/// El archivo elegido, en una línea, y cambiarlo.
class _FileLine extends StatelessWidget {
  const _FileLine({required this.file, required this.onChange});
  final BackupFile file;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          file.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        Text(
          file.native ? 'Respaldo de Pisto' : 'Respaldo de Money Manager',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    final change = TextButton(
      onPressed: onChange,
      child: const Text('Cambiar'),
    );
    return Row(
      children: [
        Icon(
          LucideIcons.fileText,
          size: 24,
          color: theme.colorScheme.onSurface,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: largeText(context)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [info, change],
                )
              : info,
        ),
        if (!largeText(context)) change,
      ],
    );
  }
}

/// Money Manager guarda las fechas sin decir de qué hora son.
class _Zone extends StatelessWidget {
  const _Zone({required this.offset, required this.onChanged});
  final String offset;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Las fechas del archivo están en hora de',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 8),
      PillSegments<String>(
        label: 'Hora de las fechas del archivo',
        selected: offset,
        segments: const [
          PillSegment('-06:00', 'Honduras'),
          PillSegment('+00:00', 'UTC'),
        ],
        onSelected: onChanged,
      ),
    ],
  );
}

/// Ese archivo ya se trajo: se ofrece su espacio en vez de crear otro.
class _AlreadyHere extends StatelessWidget {
  const _AlreadyHere({required this.name});
  final String? name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.circleCheck, color: theme.colorScheme.onSurface),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WholeWords(
                  'Este respaldo ya lo trajiste',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  name == null
                      ? 'Ya tiene su espacio. No hace falta crear otro.'
                      : 'Está en «$name». No hace falta crear otro.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Un nombre y su dato. Con letra grande el dato baja de línea, entero.
class _Pair extends StatelessWidget {
  const _Pair({
    required this.name,
    required this.amount,
    this.detail = '',
    this.tag,
  });
  final String name, amount, detail;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final value = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        amount,
        maxLines: 1,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    final large = largeText(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WholeWords(name, style: theme.textTheme.bodyMedium),
                  if (tag case final tag?) Text(tag, style: muted),
                  if (detail.isNotEmpty) Text(detail, style: muted),
                  if (large) value,
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: 12), value],
          ],
        ),
      ),
    );
  }
}
