import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/session_controller.dart';
import 'form_sheet.dart';

/// Cambiar la contraseña con la sesión abierta. Pide la actual y la comprueba
/// antes de tocar nada: con el teléfono desbloqueado en otras manos no basta con
/// entrar aquí. Se cierra con `true` si quedó cambiada.
class PasswordSheet extends StatefulWidget {
  const PasswordSheet({super.key, required this.auth});
  final AuthGateway auth;

  @override
  State<PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<PasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController(),
      _password = TextEditingController(),
      _confirm = TextEditingController();
  bool _busy = false, _hidden = true;
  String? _error;

  bool get _dirty =>
      [_current, _password, _confirm].any((field) => field.text.isNotEmpty);

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? failure;
    try {
      await widget.auth.signIn(widget.auth.email!, _current.text);
      await widget.auth.updatePassword(_password.text);
    } catch (error) {
      failure = passwordFailure(error);
    }
    if (!mounted) return;
    if (failure == null) return Navigator.pop(context, true);
    setState(() {
      _busy = false;
      _error = failure;
    });
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    required String? Function(String value) validator,
    bool first = false,
    bool last = false,
  }) => TextFormField(
    controller: controller,
    enabled: !_busy,
    autofocus: first,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [first ? AutofillHints.password : AutofillHints.newPassword],
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(LucideIcons.lock),
      suffixIcon: first
          ? IconButton(
              tooltip: _hidden ? 'Mostrar contraseñas' : 'Ocultar contraseñas',
              onPressed: () => setState(() => _hidden = !_hidden),
              icon: Icon(_hidden ? LucideIcons.eye : LucideIcons.eyeOff),
            )
          : null,
    ),
    onChanged: (_) => setState(() {}),
    onFieldSubmitted: last ? (_) => _save() : null,
    validator: (value) => validator(value ?? ''),
  );

  @override
  Widget build(BuildContext context) => FormSheet(
    title: 'Cambiar contraseña',
    action: 'Cambiar',
    dirty: _dirty,
    busy: _busy,
    error: _error,
    discard: 'Tu contraseña sigue siendo la de antes.',
    onSave: _save,
    children: [
      AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            children: [
              _field(
                _current,
                'Contraseña actual',
                first: true,
                validator: (value) =>
                    value.isEmpty ? 'Escribe la que usas ahora.' : null,
              ),
              const SizedBox(height: 14),
              _field(
                _password,
                'Contraseña nueva',
                validator: (value) => value.length < 8
                    ? 'Usa al menos 8 caracteres.'
                    : value == _current.text
                    ? 'Elige una distinta de la actual.'
                    : null,
              ),
              const SizedBox(height: 14),
              _field(
                _confirm,
                'Repite la contraseña nueva',
                last: true,
                validator: (value) => value != _password.text
                    ? 'Las contraseñas no coinciden.'
                    : null,
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
