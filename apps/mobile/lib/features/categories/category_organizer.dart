import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/apply_bar.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/tinted_dot.dart';
import '../merchants/merchant.dart';
import '../workspaces/finance_repository.dart';
import 'category.dart';
import 'category_icons.dart';
import 'category_palette.dart';
import 'category_style_editor.dart';
import 'category_suggestions.dart';
import '../../core/widgets/pisto_loader.dart';
import '../../core/widgets/pressable.dart';

class _Row {
  _Row(this.category, this.suggestion)
    : icon = suggestion?.icon ?? genericCategoryIcon,
      color = suggestion?.color ?? _validColor(category.color),
      selected = suggestion != null;
  final Category category;
  final CategorySuggestion? suggestion;
  String icon, color;
  bool selected;
  bool failed = false;

  static String _validColor(String? value) =>
      RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value ?? '')
      ? value!.toLowerCase()
      : defaultCategoryColor;

  /// Ya tiene un icono propio (sugerido o elegido a mano), no el genérico.
  bool get decided => icon != genericCategoryIcon;
}

/// Lo que se guardó al organizar y lo que quedó sin guardar de lo elegido.
typedef CategoriesOrganized = ({int applied, int left});

/// Asistente para ponerle icono y color a las categorías que siguen con el
/// genérico (las importadas, por ejemplo). Propone según el nombre; el usuario
/// revisa, cambia lo que quiera y aplica. Nada se guarda hasta «Aplicar». Se cierra
/// con [CategoriesOrganized], o con nada si no se intentó guardar.
class CategoryOrganizerScreen extends StatefulWidget {
  const CategoryOrganizerScreen({
    super.key,
    required this.workspace,
    required this.repository,
    this.onSaved,
  });
  final Workspace workspace;
  final FinanceRepository repository;

  /// Cada una según se guarda.
  final ValueChanged<Category>? onSaved;
  @override
  State<CategoryOrganizerScreen> createState() =>
      _CategoryOrganizerScreenState();
}

class _CategoryOrganizerScreenState extends State<CategoryOrganizerScreen> {
  List<_Row> _rows = [];
  bool _loading = true, _applying = false;
  String? _error;
  int _done = 0, _total = 0, _applied = 0;

  /// Se intentó guardar algo: al salir hay que decir cómo quedó.
  bool _attempted = false;

  /// Se pidió salir mientras guardaba: se termina la que va y se sale.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all = await widget.repository.categories(widget.workspace.id);
      if (!mounted) return;
      setState(() {
        _rows = [
          for (final category in all)
            if (!category.archived &&
                needsPresentation(category) &&
                merchantOfCategory(category) == null)
              _Row(
                category,
                suggestCategory(category.name, kind: category.kind),
              ),
        ];
      });
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'No pudimos cargar tus categorías. Revisa tu conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit(_Row row) async {
    if (_applying) return;
    final style = await showCategoryStyleEditor(
      context,
      name: row.category.name,
      icon: row.icon,
      color: row.color,
      kind: row.category.kind,
    );
    if (style == null || !mounted) return;
    setState(() {
      row.icon = style.icon;
      row.color = style.color;
      // Quien elige a mano lo quiere aplicar; el genérico no hay que aplicarlo.
      row.selected = row.decided;
      row.failed = false;
    });
  }

  /// Sale contando lo guardado. Mientras guarda no corta a medias: espera a la que
  /// va, y las demás quedan como estaban.
  void _leave() {
    if (_applying) {
      setState(() => _leaving = true);
      return;
    }
    Navigator.pop<CategoriesOrganized>(
      context,
      _attempted
          ? (applied: _applied, left: _rows.where((r) => r.selected).length)
          : null,
    );
  }

  /// Guarda las elegidas, o solo [one] si se reintenta una.
  Future<void> _apply([_Row? one]) async {
    if (_applying) return;
    final chosen = one == null
        ? _rows.where((r) => r.selected).toList()
        : [one..selected = true];
    if (chosen.isEmpty) return;
    _attempted = true;
    setState(() {
      _applying = true;
      _done = 0;
      _total = chosen.length;
      _error = null;
    });
    var failures = 0;
    for (final row in chosen) {
      if (_leaving) break;
      try {
        final saved = await widget.repository.saveCategory(
          widget.workspace.id,
          {'name': row.category.name, 'color': row.color, 'icon': row.icon},
          id: row.category.id,
        );
        _applied++;
        widget.onSaved?.call(saved);
        if (mounted) {
          setState(() {
            _rows.remove(row);
            _done++;
          });
        }
      } catch (_) {
        failures++;
        if (mounted) {
          setState(() {
            row.failed = true;
            _done++;
          });
        }
      }
      if (!mounted) return;
    }
    if (!mounted) return;
    setState(() {
      _applying = false;
      if (failures > 0) {
        _error =
            '$failures ${failures == 1 ? 'categoría no se pudo actualizar' : 'categorías no se pudieron actualizar'}. Revisa tu conexión y vuelve a aplicar.';
      }
    });
    // Al reintentar una sola pueden quedar otras por aplicar.
    if (_leaving || (failures == 0 && !_rows.any((r) => r.selected))) _leave();
  }

  Widget _tile(_Row row) {
    final theme = Theme.of(context);
    final info = categoryIconFor(row.icon);
    final large = largeText(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        label:
            '${row.category.name}, ${row.failed ? 'no se pudo guardar. Toca para reintentar.' : '${row.decided ? info.label : 'sin icono'}. Toca para cambiar.'}',
        child: Sinks(
          child: InkWell(
            onTap: _applying
                ? null
                : () => row.failed ? _apply(row) : _edit(row),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Checkbox(
                    value: row.selected,
                    onChanged: _applying || !row.decided
                        ? null
                        : (value) =>
                              setState(() => row.selected = value ?? false),
                  ),
                  TintedDot(
                    color: categoryColor(row.color),
                    icon: row.decided ? info.icon : null,
                    initial: String.fromCharCode(row.category.name.runes.first)
                        .toUpperCase(),
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.category.name,
                          maxLines: large ? null : 2,
                          overflow: large ? null : TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                        Text(
                          row.failed
                              ? 'No pudimos guardarlo. Toca para reintentar.'
                              : row.decided
                              ? '${info.label} · ${paletteName(row.color)} · ${row.category.kind == 'income' ? 'ingreso' : 'gasto'}'
                              : 'Toca para elegir icono y color',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: row.failed
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    row.failed
                        ? LucideIcons.rotateCw
                        : LucideIcons.chevronRight,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final proposed = _rows.where((r) => r.suggestion != null).toList();
    final others = _rows.where((r) => r.suggestion == null).toList();
    final pending = _rows.where((r) => r.selected).length;
    return PopScope(
      canPop: !_applying && !_attempted,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Organizar categorías')),
        body: SafeArea(
          child: _loading
              ? const Center(child: PistoLoader())
              : _error != null && _rows.isEmpty
              ? Center(
                  child: ErrorPanel(message: _error!, retry: _load),
                )
              : _rows.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Todas tus categorías ya tienen icono.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                            child: Text(
                              'Estas categorías tienen el icono genérico. Les proponemos uno según su nombre. Cambia lo que quieras. Nada se guarda hasta que aplicas.',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ),
                          if (proposed.isNotEmpty) ...[
                            _Header('Con propuesta (${proposed.length})'),
                            for (final row in proposed) _tile(row),
                          ],
                          if (others.isNotEmpty) ...[
                            _Header('Sin propuesta (${others.length})'),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                              child: Text(
                                'No reconocimos estos nombres. Elige un icono o déjalos como están.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            for (final row in others) _tile(row),
                          ],
                        ],
                      ),
                    ),
                    if (_applying)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LinearProgressIndicator(
                              value: _total == 0 ? null : _done / _total,
                            ),
                            const SizedBox(height: 4),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _leaving
                                    ? 'Terminando la que va…'
                                    : 'Guardando $_done de $_total…',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ApplyBar(
                      onDismiss: _applying ? null : _leave,
                      onApply: _applying || pending == 0
                          ? null
                          : () => _apply(),
                      applyLabel: pending == 0
                          ? 'Aplicar'
                          : 'Aplicar $pending ${pending == 1 ? 'cambio' : 'cambios'}',
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}
