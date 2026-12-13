import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/pisto_loader.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/title_bar.dart';
import '../workspaces/finance_repository.dart';
import 'inbox_repository.dart';

/// Conectar los avisos del banco: la llave que usa el script de Gmail y los
/// pasos para instalarlo.
class NoticeKeysScreen extends StatefulWidget {
  const NoticeKeysScreen({
    super.key,
    required this.workspace,
    required this.inbox,
  });
  final Workspace workspace;
  final InboxRepository inbox;

  @override
  State<NoticeKeysScreen> createState() => _NoticeKeysScreenState();
}

class _NoticeKeysScreenState extends State<NoticeKeysScreen> {
  List<NoticeKey>? _keys;
  String? _error;

  /// La llave recién creada: se muestra una sola vez.
  String? _fresh;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final keys = await widget.inbox.keys(widget.workspace.id);
      if (mounted) setState(() => _keys = keys);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is ApiException
              ? error.message
              : 'No pudimos cargar tus llaves. Revisa tu conexión.',
        );
      }
    }
  }

  Future<void> _create() async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final key = await widget.inbox.createKey(widget.workspace.id);
      if (!mounted) return;
      Haptics.saved();
      setState(() => _fresh = key);
      await _load();
    } catch (error) {
      if (mounted) {
        _toast(
          error is ApiException
              ? error.message
              : 'No pudimos crear la llave. Revisa tu conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _revoke(NoticeKey key) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Desconectar esta llave?'),
        content: Text(
          'El script que usa la llave …${key.hint} dejará de mandar avisos. '
          'Lo que ya llegó se queda en «Por confirmar».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desconectar'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await widget.inbox.revokeKey(widget.workspace.id, key.id);
      if (!mounted) return;
      if (_fresh?.endsWith(key.hint) ?? false) setState(() => _fresh = null);
      await _load();
    } catch (error) {
      if (mounted) {
        _toast(
          error is ApiException
              ? error.message
              : 'No pudimos desconectarla. Revisa tu conexión.',
        );
      }
    }
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _fresh!));
    Haptics.selection();
    if (mounted) _toast('Llave copiada. Pégala en el script.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final keys = _keys;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return PistoPage(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const ScreenTitle(
            'Avisos del banco',
            subtitle: 'Tus compras llegan solas a «Por confirmar»',
          ),
          const SizedBox(height: 16),
          Text(
            'Un pequeño script en tu cuenta de Google busca cada 10 minutos '
            'solo los avisos de BAC, Promerica, Ficohsa, Atlántida y Kash, y '
            'se los manda a Pisto con esta llave. Pisto no entra a tu correo.',
            style: muted,
          ),
          const SizedBox(height: 20),
          AnimatedSize(
            duration: motionDuration(context, PistoMotion.standard),
            curve: Curves.easeOutCubic,
            child: _fresh == null
                ? const SizedBox(width: double.infinity)
                : _FreshKey(value: _fresh!, onCopy: _copy),
          ),
          if (_error != null)
            ErrorPanel(message: _error!, retry: _load)
          else if (keys == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: PistoLoader()),
            )
          else ...[
            if (keys.isNotEmpty) ...[
              Text('Llaves conectadas', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final key in keys)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.keyRound),
                  title: Text('Llave …${key.hint}'),
                  subtitle: Text(
                    key.lastUsed == null
                        ? 'Creada el ${formatDay(key.created)} · aún sin avisos'
                        : 'Último aviso: ${formatDateTime(key.lastUsed!)}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Desconectar',
                    onPressed: () => _revoke(key),
                    icon: const Icon(LucideIcons.unplug),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: _creating ? null : _create,
              icon: _creating
                  ? const PistoLoader(size: 16, label: 'Creando')
                  : const Icon(LucideIcons.plus),
              label: Text(keys.isEmpty ? 'Crear llave' : 'Crear otra llave'),
            ),
          ],
          const SizedBox(height: 24),
          Text('Cómo conectarlo', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final (i, step) in const [
            'Crea una llave aquí y cópiala.',
            'En la computadora, entra a script.google.com con la cuenta donde te '
                'llegan los avisos y crea un proyecto nuevo.',
            'Pega el script «avisos-pisto.gs» y, en Configuración del proyecto, '
                'agrega la propiedad PISTO_KEY con tu llave.',
            'Ejecuta «instalar» y acepta los permisos. Listo: los avisos de los '
                'últimos 7 días llegan a «Por confirmar».',
          ].indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: scheme.secondaryContainer,
                    child: Text(
                      '${i + 1}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(step, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Para apagarlo, desconecta la llave: el script deja de funcionar al '
            'instante.',
            style: muted,
          ),
        ],
      ),
    );
  }
}

class _FreshKey extends StatelessWidget {
  const _FreshKey({required this.value, required this.onCopy});
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        color: scheme.secondaryContainer.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tu llave nueva',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Cópiala ahora: por seguridad no se vuelve a mostrar.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SelectableText(
                value,
                key: const ValueKey('notice-key'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: onCopy,
                  icon: const Icon(LucideIcons.copy, size: 18),
                  label: const Text('Copiar llave'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
