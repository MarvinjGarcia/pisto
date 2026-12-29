import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../brand/pisto_loading.dart';

import 'session_controller.dart';
import 'phone_unlock.dart';
import 'workspace_protection.dart';
import 'lock_cover.dart';

/// Covers the Navigator, including sheets, forms and back navigation.
class WorkspaceProtectionGate extends StatefulWidget {
  const WorkspaceProtectionGate({
    super.key,
    required this.controller,
    required this.session,
    required this.child,
    this.spaceIcon,
  });

  /// El color y el icono de un espacio, a este tamaño.
  final Widget Function(String id, String name, double size)? spaceIcon;
  final WorkspaceProtection controller;
  final SessionController session;
  final Widget child;
  @override
  State<WorkspaceProtectionGate> createState() =>
      _WorkspaceProtectionGateState();
}

class _WorkspaceProtectionGateState extends State<WorkspaceProtectionGate>
    with WidgetsBindingObserver {
  bool _leaving = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      widget.controller.lock();
    } else if (state == AppLifecycleState.resumed) {
      widget.controller.resume();
    }
  }

  Future<void> _signOut() async {
    if (_leaving || widget.controller.busy) return;
    setState(() => _leaving = true);
    try {
      await widget.session.gateway.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No pudimos cerrar sesión. Reintenta.')),
        );
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final protection = widget.controller;
      final blocked = protection.blocked;
      return Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: blocked,
            child: ExcludeSemantics(
              excluding: blocked,
              child: Offstage(
                offstage: blocked,
                child: TickerMode(
                  enabled: !blocked || protection.transitioning,
                  child: widget.child,
                ),
              ),
            ),
          ),
          if (protection.transitioning)
            const Scaffold(body: PistoLoadingView())
          else
            // Al desbloquear se desvanece sobre el espacio, sin corte.
            LockCover(
              locked: blocked,
              builder: (context) => Scaffold(
                body: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (protection.active case final id?
                              when widget.spaceIcon != null) ...[
                            widget.spaceIcon!(
                              id,
                              protection.spaces[id] ?? '',
                              64,
                            ),
                            const SizedBox(height: 12),
                            const Icon(LucideIcons.lock, size: 22),
                            const SizedBox(height: 8),
                          ] else ...[
                            const Icon(LucideIcons.lock, size: 40),
                            const SizedBox(height: 16),
                          ],
                          Text(
                            'Espacio protegido',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(protection.spaces[protection.active] ?? ''),
                          const SizedBox(height: 8),
                          Text(
                            'Confirma tu identidad con ${PhoneUnlock.either}.',
                            textAlign: TextAlign.center,
                          ),
                          if (protection.message != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                protection.message!,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed:
                                protection.busy ||
                                    protection.transitioning ||
                                    _leaving
                                ? null
                                : () => protection.enter(protection.active!),
                            icon: Icon(PhoneUnlock.icon),
                            label: Text(
                              protection.busy
                                  ? 'Verificando…'
                                  : 'Desbloquear espacio',
                            ),
                          ),
                          for (final space in protection.spaces.entries)
                            if (space.key != protection.active &&
                                (protection.canSelect?.call() ?? false))
                              TextButton.icon(
                                onPressed:
                                    protection.busy ||
                                        protection.transitioning ||
                                        _leaving
                                    ? null
                                    : () =>
                                          protection.onSelect?.call(space.key),
                                icon:
                                    widget.spaceIcon?.call(
                                      space.key,
                                      space.value,
                                      26,
                                    ) ??
                                    const Icon(LucideIcons.layers),
                                label: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text('Usar ${space.value}'),
                                    ),
                                    if (protection.isProtected(space.key)) ...[
                                      const SizedBox(width: 6),
                                      const Icon(LucideIcons.lock, size: 14),
                                    ],
                                  ],
                                ),
                              ),
                          TextButton(
                            onPressed:
                                protection.busy ||
                                    protection.transitioning ||
                                    _leaving
                                ? null
                                : _signOut,
                            child: const Text('Cerrar sesión'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
