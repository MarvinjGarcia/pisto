import 'package:flutter/material.dart';

import 'form_sheet.dart';

/// Cambiar el nombre. [onSave] lo guarda y devuelve qué falló, o nada.
class NameSheet extends StatefulWidget {
  const NameSheet({super.key, required this.name, required this.onSave});
  final String name;
  final Future<String?> Function(String name) onSave;

  @override
  State<NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<NameSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  bool _busy = false;
  String? _error;

  bool get _dirty => _name.text.trim() != widget.name.trim();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (!_dirty) return Navigator.pop(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await widget.onSave(_name.text.trim());
    if (!mounted) return;
    if (failure == null) return Navigator.pop(context);
    setState(() {
      _busy = false;
      _error = failure;
    });
  }

  @override
  Widget build(BuildContext context) => FormSheet(
    title: 'Tu nombre',
    action: 'Guardar',
    dirty: _dirty,
    busy: _busy,
    error: _error,
    discard: 'El nombre que escribiste no se ha guardado.',
    onSave: _save,
    children: [
      Form(
        key: _form,
        child: TextFormField(
          controller: _name,
          enabled: !_busy,
          autofocus: true,
          maxLength: 100,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.name],
          decoration: const InputDecoration(
            labelText: 'Nombre',
            helperText: 'Así te saluda Pisto.',
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
          onFieldSubmitted: (_) => _save(),
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Escribe tu nombre.' : null,
        ),
      ),
    ],
  );
}
