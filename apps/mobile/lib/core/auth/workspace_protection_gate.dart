import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../brand/pisto_loading.dart';

import 'session_controller.dart';
import 'workspace_protection.dart';

/// Covers the Navigator, including sheets, forms and back navigation.
class WorkspaceProtectionGate extends StatefulWidget {
  const WorkspaceProtectionGate({
    super.key,
    required this.controller,
    required this.session,
    required this.child,
  });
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
          else if (blocked)
            Scaffold(
              body: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.lock, size: 40),
                        const SizedBox(height: 16),
                        Text(
                          'Espacio protegido',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(protection.spaces[protection.active] ?? ''),
                        const SizedBox(height: 8),
                        const Text(
                          'Confirma tu identidad con la huella o el bloqueo de tu teléfono.',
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
                          icon: const Icon(LucideIcons.fingerprintPattern),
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
                                  : () => protection.onSelect?.call(space.key),
                              icon: Icon(
                                protection.isProtected(space.key)
                                    ? LucideIcons.lock
                                    : LucideIcons.layers,
                              ),
                              label: Text('Usar ${space.value}'),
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
        ],
      );
    },
  );
}
