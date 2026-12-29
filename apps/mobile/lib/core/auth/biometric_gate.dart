import 'package:flutter/material.dart';

import 'biometric_lock.dart';
import 'phone_unlock.dart';
import 'session_controller.dart';
import '../brand/pisto_loading.dart';
import '../motion/motion.dart';

/// Above the Navigator so sheets, routes, back navigation and deep links cannot
/// expose financial UI while locked. Offstage preserves unsaved form state.
class BiometricGate extends StatefulWidget {
  const BiometricGate({
    super.key,
    required this.lock,
    required this.session,
    required this.child,
    this.now = DateTime.now,
  });
  final BiometricLock lock;
  final SessionController session;
  final Widget child;
  final DateTime Function() now;
  @override
  State<BiometricGate> createState() => _BiometricGateState();
}

class _BiometricGateState extends State<BiometricGate>
    with WidgetsBindingObserver {
  bool _leaving = false;

  /// «Volver a iniciar sesión» was tapped: say what it does before doing it.
  bool _confirming = false;
  DateTime? _backgroundedAt;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.lock.addListener(_askSoon);
    _askSoon();
  }

  @override
  void didUpdateWidget(BiometricGate old) {
    super.didUpdateWidget(old);
    if (old.lock == widget.lock) return;
    old.lock.removeListener(_askSoon);
    widget.lock.addListener(_askSoon);
    _askSoon();
  }

  /// Opens the system prompt by itself, once the lock screen is on view.
  void _askSoon() {
    if (!widget.lock.blocked) {
      _confirming = false;
      return;
    }
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _ask())
      ..ensureVisualUpdate();
  }

  void _ask() {
    if (!mounted || _leaving || _confirming) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    if (widget.lock.takePrompt()) widget.lock.unlock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Notification shade and the system biometric prompt may only remove focus.
    // Protect the session when the application actually leaves the foreground.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_backgroundedAt == null) {
        _backgroundedAt = widget.now();
        // Lock now, but do not count on this to hide the balances in the recent
        // apps: from here on Flutter no longer paints. The system covers those
        // (see RecentsCover).
        widget.lock.lock(rememberBackgroundSession: true);
      }
    } else if (state == AppLifecycleState.resumed && _backgroundedAt != null) {
      final elapsed = widget.now().difference(_backgroundedAt!);
      _backgroundedAt = null;
      widget.lock.resumeAfterBackground(elapsed, widget.lock.grace);
      _askSoon();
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
      if (mounted) {
        setState(() {
          _leaving = false;
          _confirming = false;
        });
      }
    }
  }

  @override
  void dispose() {
    widget.lock.removeListener(_askSoon);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Widget _unlock(BuildContext context) {
    final lock = widget.lock;
    final issue = lock.issue;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Bienvenido de nuevo',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Text(
          'Desbloquea con ${PhoneUnlock.either}.',
          textAlign: TextAlign.center,
        ),
        if (issue != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(_explain(issue), textAlign: TextAlign.center),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: lock.busy || !lock.ready || _leaving ? null : lock.unlock,
          icon: Icon(PhoneUnlock.icon),
          label: Text(lock.busy ? 'Verificando…' : 'Desbloquear'),
        ),
        TextButton(
          onPressed: lock.busy || _leaving
              ? null
              : () => setState(() => _confirming = true),
          child: const Text(
            'Volver a iniciar sesión',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  /// In place and not in a dialog: this screen is above the Navigator.
  Widget _signOutQuestion(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          '¿Cerrar la sesión?',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'Entrarás otra vez con tu correo y tu contraseña. El bloqueo quedará '
        'apagado: puedes activarlo de nuevo en Más → Seguridad.',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _leaving ? null : _signInAgain,
        child: Text(_leaving ? 'Cerrando sesión…' : 'Cerrar sesión'),
      ),
      TextButton(
        onPressed: _leaving ? null : () => setState(() => _confirming = false),
        child: const Text('Cancelar'),
      ),
    ],
  );

  static String _explain(LockIssue issue) => switch (issue) {
    LockIssue.unavailable =>
      'Este teléfono ya no tiene ${PhoneUnlock.neither}. Actívalo en sus '
          'ajustes o vuelve a iniciar sesión.',
    LockIssue.rejected => 'No se confirmó tu identidad. Inténtalo otra vez.',
    LockIssue.tooMany =>
      'Demasiados intentos. Espera un momento y vuelve a probar.',
    LockIssue.failed =>
      'No pudimos verificar tu identidad. Reintenta o vuelve a iniciar sesión.',
    LockIssue.unreadable =>
      'No pudimos leer la configuración de seguridad. Vuelve a iniciar sesión.',
  };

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
                            _AfterIntro(
                              child: _confirming
                                  ? _signOutQuestion(context)
                                  : _unlock(context),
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

/// Lo que va bajo el logotipo: espera a que este llegue a su sitio. Al abrir, el
/// círculo de la entrada pasa justo por encima y taparía el texto.
class _AfterIntro extends StatelessWidget {
  const _AfterIntro({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: PistoBrandIntro.progress,
    child: child,
    builder: (context, done, child) => Opacity(
      opacity: reduceMotion(context)
          ? 1
          : const Interval(.38, .6, curve: Curves.easeOut).transform(done),
      child: child,
    ),
  );
}
