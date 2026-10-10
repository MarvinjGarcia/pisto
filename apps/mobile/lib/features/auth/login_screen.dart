import 'package:flutter/material.dart';

import '../../core/auth/session_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});
  final AuthGateway auth;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _register = false, _confirmHidden = true;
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
      if (_register) {
        final signedIn = await widget.auth.signUp(
          _email.text.trim(),
          _password.text,
        );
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
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = _register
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
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Money Manager')),
    body: SafeArea(
      child: Center(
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
                    const Icon(Icons.account_balance_wallet_outlined, size: 56),
                    const SizedBox(height: 24),
                    Text(
                      _register ? 'Crear cuenta' : 'Iniciar sesión',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _register
                          ? 'Tu cuenta sirve tanto en la app como en la web.'
                          : 'Usa la misma cuenta que creaste en la web. No necesitas registrarte de nuevo.',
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
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: (value) =>
                          value != null &&
                              RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                  .hasMatch(value.trim())
                          ? null
                          : 'Escribe un correo válido.',
                    ),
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
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _hidden
                              ? 'Mostrar contraseña'
                              : 'Ocultar contraseña',
                          onPressed: _busy
                              ? null
                              : () => setState(() => _hidden = !_hidden),
                          icon: Icon(
                            _hidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => value == null || value.isEmpty
                          ? 'Escribe tu contraseña.'
                          : _register && value.length < 8
                          ? 'Usa al menos 8 caracteres.'
                          : null,
                    ),
                    if (_register) ...[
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
                          prefixIcon: const Icon(Icons.lock_outline),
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
                              _confirmHidden
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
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
                            ? (_register ? 'Creando cuenta…' : 'Ingresando…')
                            : (_register ? 'Registrarme' : 'Ingresar'),
                      ),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _register = !_register;
                              _password.clear();
                              _confirm.clear();
                              _hidden = _confirmHidden = true;
                              _error = _message = null;
                              _form.currentState?.reset();
                            }),
                      child: Text(
                        _register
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
      ),
    ),
  );
}
