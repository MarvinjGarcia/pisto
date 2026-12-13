import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'biometric_lock.dart';
import 'session_controller.dart';
import '../brand/pisto_loading.dart';

/// Above the Navigator so sheets, routes, back navigation and deep links cannot
/// expose financial UI while locked. Offstage preserves unsaved form state.
class BiometricGate extends StatefulWidget {
  const BiometricGate({
    super.key,
    required this.lock,
    required this.session,
    required this.child,
    this.backgroundGracePeriod = backgroundUnlockGracePeriod,
    this.now = DateTime.now,
  });
  final BiometricLock lock;
  final SessionController session;
  final Widget child;
  final Duration backgroundGracePeriod;
  final DateTime Function() now;
  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate>
    with WidgetsBindingObserver {
  bool _leaving = false;
  DateTime? _backgroundedAt;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Notification shade and the system biometric prompt may only remove focus.
    // Protect the session when the application actually leaves the foreground.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_backgroundedAt == null) {
        _backgroundedAt = widget.now();
        // Hide immediately so Android's app switcher never captures balances.
        widget.lock.lock(rememberBackgroundSession: true);
      }
    } else if (state == AppLifecycleState.resumed && _backgroundedAt != null) {
      final elapsed = widget.now().difference(_backgroundedAt!);
      _backgroundedAt = null;
      widget.lock.resumeAfterBackground(elapsed, widget.backgroundGracePeriod);
    }
  }

  Future<void> _signInAgain() async {
    if (_leaving || widget.lock.busy) return;
    setState(() => _leaving = true);
    try {
      final id = widget.lock.user;
      await widget.session.gateway.signOut();
      if (id != null) await widget.lock.resetAfterSignOut(id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No pudimos cerrar sesión. Intenta nuevamente.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BiometricScope(
    controller: widget.lock,
    child: ListenableBuilder(
      listenable: widget.lock,
      builder: (context, _) {
        final blocked = widget.lock.blocked;
        return Stack(
          children: [
            ExcludeFocus(
              excluding: blocked,
              child: ExcludeSemantics(
                excluding: blocked,
                child: Offstage(
                  offstage: blocked,
                  child: TickerMode(enabled: !blocked, child: widget.child),
                ),
              ),
            ),
            if (blocked)
              Positioned.fill(
                child: Scaffold(
                  body: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const PistoBrandIntro(loading: false),
                            const SizedBox(height: 20),
                            Text(
                              'Bienvenido de nuevo',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Desbloquea con la biometría de tu teléfono para continuar.',
                              textAlign: TextAlign.center,
                            ),
                            if (widget.lock.message != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                child: Text(
                                  widget.lock.message!,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              onPressed:
                                  widget.lock.busy ||
                                      !widget.lock.ready ||
                                      _leaving
                                  ? null
                                  : widget.lock.unlock,
                              icon: const Icon(LucideIcons.fingerprintPattern),
                              label: Text(
                                widget.lock.busy
                                    ? 'Verificando…'
                                    : 'Desbloquear',
                              ),
                            ),
                            TextButton(
                              onPressed: widget.lock.busy || _leaving
                                  ? null
                                  : _signInAgain,
                              child: const Text('Volver a iniciar sesión'),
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
    ),
  );
}
