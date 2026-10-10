import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/operation_id.dart';
import '../../core/widgets/picker_field.dart';
import '../../core/widgets/tinted_dot.dart';
import '../workspaces/finance_repository.dart';
import 'category.dart';
import 'category_icon_picker.dart';
import 'category_icons.dart';
import 'category_palette.dart';
import 'category_suggestions.dart';
import 'category_swatches.dart';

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
  late String _color =
      RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(widget.category?.color ?? '')
      ? widget.category!.color!.toLowerCase()
      : defaultCategoryColor;
  late String _kind = widget.category?.kind ?? 'expense';
  late String _icon = categoryIconIndex.containsKey(widget.category?.icon)
      ? widget.category!.icon!
      : genericCategoryIcon;

  /// Mientras el usuario no elija icono ni color, el nombre los propone solo.
  bool _chosen = false;
  bool _busy = false;
  String? _error;
  Map<String, Object?>? _attempt;
  bool get _locked => _busy || _attempt != null;

  void _suggest() {
    if (_chosen || widget.category != null) return;
    final suggestion = suggestCategory(_name.text, kind: _kind);
    setState(() {
      _icon = suggestion?.icon ?? genericCategoryIcon;
      _color = suggestion?.color ?? defaultCategoryColor;
    });
  }

  Future<void> _pickIcon() async {
    final icon = await showCategoryIconPicker(
      context,
      selected: _icon,
      color: categoryColor(_color),
    );
    if (icon != null && mounted) {
      setState(() {
        _icon = icon;
        _chosen = true;
      });
    }
  }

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
          'color': _color,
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
        _error = cause is ApiException
            ? cause.message
            : 'No pudimos confirmar el guardado. Reintenta con los mismos datos.';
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = categoryIconFor(_icon);
    return PopScope(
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    TintedDot(
                      color: categoryColor(_color),
                      icon: _icon == genericCategoryIcon ? null : info.icon,
                      initial: _name.text.trim().isEmpty
                          ? '?'
                          : String.fromCharCode(
                              _name.text.trim().runes.first,
                            ).toUpperCase(),
                      size: 52,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextFormField(
                        controller: _name,
                        enabled: !_locked,
                        maxLength: 100,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) {
                          setState(() {});
                          _suggest();
                        },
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
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (widget.category == null)
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'expense', label: Text('Gasto')),
                      ButtonSegment(value: 'income', label: Text('Ingreso')),
                    ],
                    selected: {_kind},
                    onSelectionChanged: _locked
                        ? null
                        : (value) {
                            setState(() => _kind = value.single);
                            _suggest();
                          },
                  )
                else
                  Text(
                    'Tipo: ${_kind == 'income' ? 'Ingreso' : 'Gasto'}. No cambia al editar.',
                  ),
                const SizedBox(height: 16),
                PickerField(
                  label: 'Icono',
                  value: info.label,
                  leading: Icon(info.icon, color: categoryColor(_color)),
                  onTap: _locked ? null : _pickIcon,
                ),
                const SizedBox(height: 16),
                Text(
                  'Color · ${paletteName(_color)}',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                CategorySwatches(
                  selected: _color,
                  enabled: !_locked,
                  onSelected: (hex) => setState(() {
                    _color = hex;
                    _chosen = true;
                  }),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                if (_attempt != null && !_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'El reintento conservará exactamente los mismos datos. Si cierras, verifica la lista antes de crear otro registro.',
                    ),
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
}
