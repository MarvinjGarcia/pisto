import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/operation_id.dart';
import '../workspaces/finance_repository.dart';
import 'category.dart';

class CategoryForm extends StatefulWidget {
  const CategoryForm({
    super.key,
    required this.workspace,
    required this.repository,
    this.category,
  });
  final Workspace workspace;
  final FinanceRepository repository;
  final Category? category;
  @override
  State<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<CategoryForm> {
  final _form = GlobalKey<FormState>();
  final _operation = operationId();
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late final _color = TextEditingController(
    text: widget.category?.color ?? '#6366f1',
  );
  late String _kind = widget.category?.kind ?? 'expense';
  late String _icon = categoryIcons.containsKey(widget.category?.icon)
      ? widget.category!.icon!
      : 'tag';
  bool _busy = false;
  String? _error;
  Map<String, Object?>? _attempt;
  bool get _locked => _busy || _attempt != null;
  Future<void> _save() async {
    if (_busy ||
        !widget.workspace.canWrite ||
        widget.category?.archived == true ||
        !_form.currentState!.validate()) {
      return;
    }
    final data =
        _attempt ??
        {
          'name': _name.text.trim(),
          'color': _color.text.trim(),
          'icon': _icon,
          if (widget.category == null) ...{
            'operationId': _operation,
            'kind': _kind,
          },
        };
    setState(() {
      _busy = true;
      _error = null;
      _attempt = data;
    });
    try {
      await widget.repository.saveCategory(
        widget.workspace.id,
        data,
        id: widget.category?.id,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (cause) {
      if (!mounted) return;
      setState(() {
        _error = cause is ApiException ? cause.message : 'No pudimos confirmar el guardado. Reintenta con los mismos datos.';
        if (cause is ApiException &&
            cause.status != null &&
            cause.status! >= 400 &&
            cause.status! < 500 &&
            cause.status != 409) {
          _attempt = null;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _color.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(
        widget.category == null ? 'Nueva categoría' : 'Editar categoría',
      ),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                enabled: !_locked,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  counterText: '',
                ),
                validator: (value) =>
                    value == null ||
                        value.trim().isEmpty ||
                        value.trim().length > 100
                    ? 'Escribe un nombre de 1 a 100 caracteres.'
                    : null,
              ),
              const SizedBox(height: 12),
              if (widget.category == null)
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de categoría',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'expense', child: Text('Gasto')),
                    DropdownMenuItem(value: 'income', child: Text('Ingreso')),
                  ],
                  onChanged: _locked
                      ? null
                      : (value) => setState(() => _kind = value!),
                )
              else
                Text(
                  'Tipo: ${_kind == 'income' ? 'Ingreso' : 'Gasto'}. No cambia al editar.',
                ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _icon,
                decoration: const InputDecoration(labelText: 'Icono'),
                items: categoryIcons.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Row(
                          children: [
                            Icon(entry.value.$2),
                            const SizedBox(width: 8),
                            Text(entry.value.$1),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _locked
                    ? null
                    : (value) => setState(() => _icon = value!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _color,
                enabled: !_locked,
                maxLength: 7,
                decoration: const InputDecoration(
                  labelText: 'Color hexadecimal',
                  counterText: '',
                  helperText: 'Formato #RRGGBB',
                ),
                onChanged: (_) => setState(() {}),
                validator: (value) =>
                    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Escribe un color como #6366f1.',
              ),
              Wrap(
                spacing: 8,
                children:
                    [
                          '#6366f1',
                          '#18864b',
                          '#dc2626',
                          '#d97706',
                          '#0284c7',
                          '#9333ea',
                        ]
                        .map(
                          (color) => ChoiceChip(
                            label: Text(color),
                            avatar: CircleAvatar(
                              backgroundColor: categoryColor(color),
                              radius: 8,
                            ),
                            selected: _color.text.toLowerCase() == color,
                            onSelected: _locked
                                ? null
                                : (_) => setState(() => _color.text = color),
                          ),
                        )
                        .toList(),
              ),
              const SizedBox(height: 12),
              Icon(
                categoryIcons[_icon]!.$2,
                color: categoryColor(_color.text),
                size: 32,
              ),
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
              if (_attempt != null && !_busy)
                const Text(
                  'El reintento conservará exactamente los mismos datos. Si cierras, verifica la lista antes de crear otro registro.',
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(
            _busy
                ? 'Guardando…'
                : _attempt != null
                ? 'Reintentar guardado'
                : 'Guardar',
          ),
        ),
      ],
    ),
  );
}
