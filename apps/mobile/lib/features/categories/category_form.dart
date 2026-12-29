import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/operation_id.dart';
import '../../core/text.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/tinted_dot.dart';
import '../profile/form_sheet.dart';
import '../workspaces/finance_repository.dart';
import 'category.dart';
import 'category_icons.dart';
import 'category_palette.dart';
import 'category_suggestions.dart';
import 'category_swatches.dart';
import 'icon_choices.dart';

/// Cómo se cerró el formulario. [category] es la que quedó guardada (o
/// [restored], una archivada que se recuperó en vez de crear otra). Sin ella no se
/// guardó nada, salvo que haya duda ([unsure]): el servidor pudo hacerlo aunque no
/// contestara.
typedef CategoryEdited = ({Category? category, bool restored, bool unsure});

/// La que ya se llama así entre las de ese tipo. Mejor una en uso que una
/// archivada.
Category? categoryNamed(
  String name,
  String kind,
  Iterable<Category> categories, {
  String? except,
}) {
  final wanted = normalizeText(name.trim());
  if (wanted.isEmpty) return null;
  final same = categories.where(
    (c) =>
        c.id != except &&
        c.kind == kind &&
        normalizeText(c.name.trim()) == wanted,
  );
  return same.where((c) => !c.archived).firstOrNull ?? same.firstOrNull;
}

/// Crear una categoría o editar una: su nombre, su icono y su color. Mientras no se
/// elijan a mano, el nombre los propone.
class CategoryForm extends StatefulWidget {
  const CategoryForm({
    super.key,
    required this.workspace,
    required this.repository,
    this.category,
    this.existing = const [],
    this.name,
    this.kind,
    this.usage,
    this.onUnsure,
  });
  final Workspace workspace;
  final FinanceRepository repository;

  /// La que se edita; nula, una nueva.
  final Category? category;

  /// Todas las del espacio, también las archivadas: para avisar si ya hay una igual.
  final List<Category> existing;

  /// Al crearla desde Registrar: el nombre que se buscaba y el tipo del
  /// movimiento, que ya no se elige.
  final String? name, kind;
  final UsageStore? usage;

  /// Se intentó guardar y no se sabe si el servidor llegó a hacerlo.
  final VoidCallback? onUnsure;
  @override
  State<CategoryForm> createState() => _CategoryFormState();
}

typedef _Saved = ({Category category, bool restored});

class _CategoryFormState extends State<CategoryForm> {
  final _operation = operationId();
  late final _category = widget.category;
  late final String _firstName = _category?.name ?? widget.name ?? '';
  late final _name = TextEditingController(text: _firstName);
  late final String _firstColor =
      RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(_category?.color ?? '')
      ? _category!.color!.toLowerCase()
      : defaultCategoryColor;
  late final String _firstIcon = categoryIconIndex.containsKey(_category?.icon)
      ? _category!.icon!
      : genericCategoryIcon;
  late String _color = _firstColor, _icon = _firstIcon;
  late String _kind = _category?.kind ?? widget.kind ?? 'expense';

  /// Se eligió icono o color a mano: el nombre deja de proponerlos.
  bool _chosen = false, _busy = false;

  /// Se pidió crearla y no llegó respuesta: solo se puede repetir lo mismo, que no
  /// la duplica.
  bool _unsure = false;
  String? _error, _nameError;

  bool get _creating => _category == null;
  bool get _locked => _busy || _unsure;
  bool get _changed =>
      _name.text.trim() != _firstName.trim() ||
      (_creating ? _chosen : _icon != _firstIcon || _color != _firstColor);

  @override
  void initState() {
    super.initState();
    // Con el nombre puesto, su icono y su color ya se proponen.
    if (_creating && _firstName.isNotEmpty) _suggest();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _suggest() {
    if (_chosen || !_creating) return;
    final suggestion = suggestCategory(_name.text, kind: _kind);
    _icon = suggestion?.icon ?? genericCategoryIcon;
    _color = suggestion?.color ?? defaultCategoryColor;
  }

  /// Un error que se sabe que no guardó nada: se puede corregir y volver a probar.
  static bool _rejected(Object cause) =>
      cause is ApiException &&
      (cause.status ?? 0) >= 400 &&
      cause.status! < 500;

  Future<void> _save() async {
    if (_busy || !widget.workspace.canWrite || _category?.archived == true) {
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Escribe un nombre.');
      return;
    }
    // Sin cambios no hay nada que guardar.
    if (!_creating && !_changed) {
      Navigator.pop(context);
      return;
    }
    await _send(
      () => widget.repository.saveCategory(widget.workspace.id, {
        'name': name,
        'color': _color,
        'icon': _icon,
        if (_creating) ...{'operationId': _operation, 'kind': _kind},
      }, id: _category?.id),
    );
  }

  /// La archivada que ya se llamaba así, en vez de otra igual.
  Future<void> _restore(Category category) => _send(
    () => widget.repository.archiveCategory(
      widget.workspace.id,
      category.id,
      false,
    ),
    restoring: true,
  );

  Future<void> _send(
    Future<Category> Function() run, {
    bool restoring = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await run();
      // Quien la deja sin icono lo ha visto: no se le vuelve a proponer.
      if (!restoring && needsPresentation(saved)) {
        await widget.usage?.addPlainCategories(widget.workspace.id, [saved.id]);
      }
      if (!mounted) return;
      Navigator.pop<_Saved>(context, (category: saved, restored: restoring));
    } catch (cause) {
      final rejected = _rejected(cause);
      if (!rejected) widget.onUnsure?.call();
      if (!mounted) return;
      final creating = _creating && !restoring;
      setState(() {
        // Tras una duda, solo un «esos datos no valen» asegura que no se creó.
        if (creating) {
          _unsure =
              !rejected ||
              (_unsure && ![400, 422].contains((cause as ApiException).status));
        }
        _error = rejected
            ? (cause as ApiException).message
            : creating
            ? 'No sabemos si llegó a crearse. Si reintentas con los mismos datos, no se duplica.'
            : 'No pudimos confirmarlo. Revisa tu conexión e inténtalo de nuevo.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final color = categoryColor(_color);
    final name = _name.text.trim();
    // La que se está creando puede haber llegado ya: no es «otra igual».
    final twin = _unsure || (!_creating && !_changed)
        ? null
        : categoryNamed(name, _kind, widget.existing, except: _category?.id);
    return FormSheet(
      title: _creating ? 'Nueva categoría' : 'Editar categoría',
      action: _unsure
          ? 'Reintentar'
          : _creating
          ? 'Crear'
          : 'Guardar',
      dirty: _unsure || _changed,
      busy: _busy,
      error: _error,
      discard: _unsure
          ? 'No sabemos si «$name» llegó a crearse. Míralo en la lista antes de crearla otra vez.'
          : _creating
          ? 'La categoría aún no se ha creado.'
          : 'Los cambios de «${_category!.name}» no se han guardado.',
      onSave: _save,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: TintedDot(
                color: color,
                icon: _icon == genericCategoryIcon
                    ? null
                    : categoryIconFor(_icon).icon,
                initial: name.isEmpty
                    ? '?'
                    : String.fromCharCode(name.runes.first).toUpperCase(),
                size: 56,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _name,
                enabled: !_locked,
                autofocus: _creating && _firstName.isEmpty,
                maxLength: 100,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Nombre',
                  counterText: '',
                  errorText: _nameError,
                ),
                onChanged: (_) => setState(() {
                  _nameError = null;
                  _suggest();
                }),
              ),
            ),
          ],
        ),
        if (twin != null)
          _Twin(
            twin,
            creating: _creating,
            onRestore: _creating && twin.archived && !_busy
                ? () => _restore(twin)
                : null,
          ),
        const SizedBox(height: 12),
        if (_creating && widget.kind == null)
          Semantics(
            label: 'Tipo',
            container: true,
            explicitChildNodes: true,
            child: Wrap(
              spacing: 8,
              children: [
                for (final (value, label) in const [
                  ('expense', 'Gasto'),
                  ('income', 'Ingreso'),
                ])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(label),
                    selected: _kind == value,
                    onSelected: _locked
                        ? null
                        : (_) => setState(() {
                            _kind = value;
                            _suggest();
                          }),
                  ),
              ],
            ),
          )
        else
          Text(
            '${_kind == 'income' ? 'De ingresos' : 'De gastos'}.'
            '${_creating ? '' : ' El tipo no se puede cambiar.'}',
            style: muted,
          ),
        const SizedBox(height: 16),
        Text('Icono', style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        IconChoices(
          selected: _icon,
          kind: _kind,
          color: color,
          enabled: !_locked,
          onSelected: (icon) => setState(() {
            _icon = icon;
            _chosen = true;
          }),
        ),
        const SizedBox(height: 12),
        Text(
          'Color · ${paletteName(_color)}',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 4),
        SwatchGrid(
          selected: _color,
          enabled: !_locked,
          onSelected: (hex) => setState(() {
            _color = hex;
            _chosen = true;
          }),
        ),
      ],
    );
  }
}

/// Ya hay una con ese nombre: no lo impide, pero se dice, y si está archivada se
/// puede recuperar con su historial.
class _Twin extends StatelessWidget {
  const _Twin(this.category, {required this.creating, this.onRestore});
  final Category category;
  final bool creating;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = category.name.trim();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: .6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  category.archived
                      ? 'Ya tienes «$name», archivada.'
                      : creating
                      ? 'Ya tienes «$name». Si la creas, habrá dos iguales.'
                      : 'Ya tienes otra «$name».',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              if (category.archived && creating)
                TextButton(
                  onPressed: onRestore,
                  child: const Text('Restaurar'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre el formulario como hoja y dice cómo se cerró.
Future<CategoryEdited> showCategoryEditor(
  BuildContext context, {
  required Workspace workspace,
  required FinanceRepository repository,
  Category? category,
  List<Category> existing = const [],
  String? name,
  String? kind,
  UsageStore? usage,
}) async {
  var unsure = false;
  final saved = await showFormSheet<_Saved>(
    context,
    CategoryForm(
      workspace: workspace,
      repository: repository,
      category: category,
      existing: existing,
      name: name,
      kind: kind,
      usage: usage,
      onUnsure: () => unsure = true,
    ),
  );
  return (
    category: saved?.category,
    restored: saved?.restored ?? false,
    unsure: saved == null && unsure,
  );
}
