import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/motion/motion.dart';
import '../../core/operation_id.dart';
import '../../core/theme/pisto_theme.dart';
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final info = categoryIconFor(_icon);
    final color = categoryColor(_color);
    final name = _name.text.trim();
    final motion = motionDuration(context, PistoMotion.standard);
    return PopScope(
      canPop: !_busy,
      child: Material(
        color: scheme.surface,
        child: Padding(
          // Sube con el teclado: los botones siguen a la vista.
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // La categoría tal como se verá, sobre un tinte de su
                        // color: cambia en vivo con el nombre, el icono y el
                        // color elegidos.
                        AnimatedContainer(
                          duration: motion,
                          curve: PistoMotion.curve,
                          color: Color.alphaBlend(
                            color.withValues(
                              alpha: theme.brightness == Brightness.dark
                                  ? .18
                                  : .12,
                            ),
                            scheme.surface,
                          ),
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                          child: Column(
                            children: [
                              Container(
                                width: 36,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: scheme.outline.withValues(alpha: .5),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Semantics(
                                header: true,
                                child: Text(
                                  widget.category == null
                                      ? 'Nueva categoría'
                                      : 'Editar categoría',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              const SizedBox(height: 16),
                              AnimatedSwitcher(
                                duration: motionDuration(
                                  context,
                                  PistoMotion.springDuration,
                                ),
                                // El resorte solo para el tamaño (se pasa
                                // un poco de 1); la opacidad, sin rebote.
                                transitionBuilder: (child, animation) =>
                                    ScaleTransition(
                                      scale: Tween(begin: .7, end: 1.0).animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: PistoMotion.spring,
                                        ),
                                      ),
                                      child: FadeTransition(
                                        opacity: CurvedAnimation(
                                          parent: animation,
                                          curve: const Interval(0, .5),
                                        ),
                                        child: child,
                                      ),
                                    ),
                                child: TintedDot(
                                  key: ValueKey((_icon, _color)),
                                  color: color,
                                  icon: _icon == genericCategoryIcon
                                      ? null
                                      : info.icon,
                                  initial: name.isEmpty
                                      ? '?'
                                      : String.fromCharCode(name.runes.first)
                                            .toUpperCase(),
                                  size: 68,
                                ),
                              ),
                              const SizedBox(height: 10),
                              ExcludeSemantics(
                                child: Text(
                                  name.isEmpty ? 'Tu categoría' : name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: name.isEmpty
                                        ? scheme.onSurfaceVariant
                                        : null,
                                  ),
                                ),
                              ),
                              Text(
                                _kind == 'income' ? 'Ingreso' : 'Gasto',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextFormField(
                                controller: _name,
                                enabled: !_locked,
                                maxLength: 100,
                                textCapitalization:
                                    TextCapitalization.sentences,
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
                              const SizedBox(height: 16),
                              if (widget.category == null)
                                SegmentedButton<String>(
                                  showSelectedIcon: false,
                                  segments: const [
                                    ButtonSegment(
                                      value: 'expense',
                                      label: Text('Gasto'),
                                    ),
                                    ButtonSegment(
                                      value: 'income',
                                      label: Text('Ingreso'),
                                    ),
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
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              const SizedBox(height: 16),
                              PickerField(
                                label: 'Icono',
                                value: info.label,
                                leading: Icon(info.icon, color: color),
                                onTap: _locked ? null : _pickIcon,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Color · ${paletteName(_color)}',
                                style: theme.textTheme.labelLarge,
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
                                      style: TextStyle(color: scheme.error),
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
                      ],
                    ),
                  ),
                ),
              ),
              // Acciones fijas abajo, como en el formulario de cuenta.
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      // Con letra grande «Guardar» baja de renglón en vez de salirse.
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => Navigator.pop(context, false),
                          child: const Text('Cancelar'),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 132),
                          child: FilledButton(
                            style: compactButtonStyle,
                            onPressed: _busy ? null : _save,
                            child: Text(
                              _busy
                                  ? 'Guardando…'
                                  : _attempt != null
                                  ? 'Reintentar guardado'
                                  : 'Guardar',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre el formulario de categoría como hoja desde abajo, igual que el de
/// cuenta. Devuelve `true` si se guardó.
Future<bool?> showCategoryEditor(
  BuildContext context, {
  required Workspace workspace,
  required FinanceRepository repository,
  Category? category,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: false,
  enableDrag: false,
  constraints: const BoxConstraints(maxWidth: 640),
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  sheetAnimationStyle: AnimationStyle(
    duration: motionDuration(context, const Duration(milliseconds: 320)),
    reverseDuration: motionDuration(context, const Duration(milliseconds: 240)),
  ),
  builder: (_) => CategoryForm(
    workspace: workspace,
    repository: repository,
    category: category,
  ),
);
