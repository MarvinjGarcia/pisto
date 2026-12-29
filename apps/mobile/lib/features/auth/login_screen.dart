import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/session_controller.dart';
import '../../core/brand/pisto_logo.dart';
import '../../core/brand/tagline.dart';
import '../../core/motion/motion.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.auth,
    this.onAuthenticated,
    this.leaving = false,
    this.onLeft,
  });
  final AuthGateway auth;
  final VoidCallback? onAuthenticated;

  /// Ya se inició sesión: el formulario se desvanece y, al terminar, avisa con
  /// [onLeft] para dar paso a la entrada de la app. Así no hay un corte.
  final bool leaving;
  final VoidCallback? onLeft;

  static const leaveDuration = Duration(milliseconds: 340);
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late final _leave = AnimationController(vsync: this);
  bool _left = false;

  /// Se va una sola vez; con «reducir animaciones», en el acto.
  void _maybeLeave() {
    if (!widget.leaving || _left) return;
    _left = true;
    // Sin reloj (la pantalla está tapada), no hay nada que desvanecer: que la
    // app no se quede esperando.
    final still = !TickerMode.valuesOf(context).enabled;
    _leave
      ..duration = still
          ? Duration.zero
          : motionDuration(context, LoginScreen.leaveDuration)
      ..forward(from: 0).whenCompleteOrCancel(() {
        if (mounted) widget.onLeft?.call();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeLeave();
  }

  @override
  void didUpdateWidget(LoginScreen old) {
    super.didUpdateWidget(old);
    if (!widget.leaving) {
      // La sesión se perdió a medio salir: el formulario vuelve entero.
      _left = false;
      if (old.leaving) _leave.value = 0;
    }
    _maybeLeave();
  }

  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _register = false, _reset = false, _confirmHidden = true;
  String? _message;
  bool _hidden = true, _busy = false;
  String? _error;
  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      if (_reset) {
        await widget.auth.sendPasswordReset(_email.text.trim());
        if (mounted) {
          // La misma respuesta exista o no el correo: no revela quién tiene cuenta.
          setState(
            () => _message = 'Si ese correo tiene una cuenta, te enviamos un enlace para crear una contraseña nueva. Revisa también la carpeta de spam.',
          );
        }
      } else if (_register) {
        final signedIn = await widget.auth.signUp(
          _email.text.trim(),
          _password.text,
        );
        if (signedIn) widget.onAuthenticated?.call();
        if (mounted && !signedIn) {
          setState(() {
            _register = false;
            _password.clear();
            _confirm.clear();
            _hidden = _confirmHidden = true;
            _form.currentState?.reset();
            _message = 'Revisa tu correo y confirma tu cuenta antes de iniciar sesión.';
          });
        }
      } else {
        await widget.auth.signIn(_email.text.trim(), _password.text);
        widget.onAuthenticated?.call();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = _reset
              ? 'No pudimos enviar el enlace. Revisa tu conexión e inténtalo de nuevo en unos minutos.'
              : _register
              ? 'No pudimos crear la cuenta. Revisa los datos, los requisitos de contraseña y tu conexión. Si ya tienes cuenta, inicia sesión.'
              : 'No pudimos iniciar sesión. Revisa tus credenciales y conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _leave.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: IgnorePointer(
        ignoring: widget.leaving,
        child: FadeTransition(
          opacity: ReverseAnimation(
            _leave.drive(CurveTween(curve: Curves.easeOut)),
          ),
          child: SlideTransition(
            position: _leave.drive(
              Tween(
                begin: Offset.zero,
                end: const Offset(0, -.06),
              ).chain(CurveTween(curve: PistoMotion.curve)),
            ),
            child: _content(context),
          ),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: PistoLogo(height: 56, seasonal: true)),
                const SizedBox(height: 8),
                Text(
                  pistoTagline,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  _reset
                      ? 'Restablecer contraseña'
                      : _register
                      ? 'Crear cuenta'
                      : 'Iniciar sesión',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  _reset
                      ? 'Escribe tu correo y te enviamos un enlace para crear una contraseña nueva.'
                      : _register
                      ? 'Crea tu cuenta con tu correo y una contraseña de al menos 8 caracteres.'
                      : 'Entra con tu correo y tu contraseña.',
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Correo electrónico',
                    prefixIcon: Icon(LucideIcons.mail),
                  ),
                  validator: (value) =>
                      value != null &&
                          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                              .hasMatch(value.trim())
                      ? null
                      : 'Escribe un correo válido.',
                ),
                if (!_reset) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: _hidden,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: [
                      _register
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(LucideIcons.lock),
                      suffixIcon: IconButton(
                        tooltip: _hidden
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        onPressed: _busy
                            ? null
                            : () => setState(() => _hidden = !_hidden),
                        icon: Icon(
                          _hidden ? LucideIcons.eye : LucideIcons.eyeOff,
                        ),
                      ),
                    ),
                    validator: (value) => value == null || value.isEmpty
                        ? 'Escribe tu contraseña.'
                        : _register && value.length < 8
                        ? 'Usa al menos 8 caracteres.'
                        : null,
                  ),
                ],
                if (_register && !_reset) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirm,
                    enabled: !_busy,
                    obscureText: _confirmHidden,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.newPassword],
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Confirmar contraseña',
                      prefixIcon: const Icon(LucideIcons.lock),
                      suffixIcon: IconButton(
                        tooltip: _confirmHidden
                            ? 'Mostrar confirmación'
                            : 'Ocultar confirmación',
                        onPressed: _busy
                            ? null
                            : () => setState(
                                () => _confirmHidden = !_confirmHidden,
                              ),
                        icon: Icon(
                          _confirmHidden ? LucideIcons.eye : LucideIcons.eyeOff,
                        ),
                      ),
                    ),
                    validator: (value) => value == null || value.isEmpty
                        ? 'Confirma tu contraseña.'
                        : value != _password.text
                        ? 'Las contraseñas no coinciden.'
                        : null,
                  ),
                ],
                const SizedBox(height: 16),
                if (_error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                if (_message != null)
                  Semantics(liveRegion: true, child: Text(_message!)),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _busy
                        ? (_reset
                              ? 'Enviando…'
                              : _register
                              ? 'Creando cuenta…'
                              : 'Ingresando…')
                        : (_reset
                              ? 'Enviar enlace'
                              : _register
                              ? 'Registrarme'
                              : 'Ingresar'),
                  ),
                ),
                if (!_register && !_reset)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _reset = true;
                            _password.clear();
                            _error = _message = null;
                            _form.currentState?.reset();
                          }),
                    child: const Text('¿Olvidaste tu contraseña?'),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          if (_reset) {
                            _reset = false;
                          } else {
                            _register = !_register;
                          }
                          _password.clear();
                          _confirm.clear();
                          _hidden = _confirmHidden = true;
                          _error = _message = null;
                          _form.currentState?.reset();
                        }),
                  child: Text(
                    _reset
                        ? 'Volver a iniciar sesión'
                        : _register
                        ? 'Ya tengo cuenta · Iniciar sesión'
                        : 'Crear cuenta',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
