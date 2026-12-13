import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/skeleton.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/catalog_controller.dart';
import '../../core/motion/content_transition.dart';
import '../../core/text.dart';
import '../../core/widgets/archive_confirmation.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/hint_banner.dart';
import '../../core/widgets/screen_title.dart';
import '../workspaces/finance_repository.dart';
import '../movements/movement_row.dart';
import 'category.dart';
import 'category_dot.dart';
import 'category_form.dart';
import 'category_organizer.dart';
import 'category_suggestions.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({
    super.key,
    required this.repository,
    required this.workspace,
  });
  final FinanceRepository repository;
  final Workspace workspace;
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late final CatalogController<Category> _catalog;
  String _kind = 'all', _query = '';
  bool _archived = false, _editing = false;
  bool get _busy => _catalog.loading || _catalog.writing || _editing;
  @override
  void initState() {
    super.initState();
    _catalog = CatalogController(
      () => widget.repository.categories(widget.workspace.id),
    );
    _catalog.load();
  }

  @override
  void dispose() {
    _catalog.dispose();
    super.dispose();
  }

  void _toast(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _edit([Category? category]) async {
    if (_busy || !widget.workspace.canWrite || category?.archived == true) {
      return;
    }
    setState(() => _editing = true);
    final saved = await showCategoryEditor(
      context,
      workspace: widget.workspace,
      repository: widget.repository,
      category: category,
    );
    if (!mounted) return;
    setState(() => _editing = false);
    await _catalog.load();
    if (mounted && saved == true) _toast('Categoría guardada.');
  }

  Future<void> _organize() async {
    if (_busy || !widget.workspace.canWrite) return;
    setState(() => _editing = true);
    final applied = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => CategoryOrganizerScreen(
          workspace: widget.workspace,
          repository: widget.repository,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _editing = false);
    await _catalog.load();
    if (mounted && applied != null && applied > 0) {
      _toast(
        applied == 1
            ? 'Se actualizó 1 categoría.'
            : 'Se actualizaron $applied categorías.',
      );
    }
  }

  Future<void> _archive(Category category) async {
    if (_busy || !widget.workspace.canWrite) return;
    if (!category.archived &&
        !await confirmArchive(
          context,
          name: category.name,
          resource: 'categoría',
        )) {
      return;
    }
    if (!mounted) return;
    final saved = await _catalog.mutate(() async {
      await widget.repository.archiveCategory(
        widget.workspace.id,
        category.id,
        !category.archived,
      );
    });
    if (mounted && saved) {
      _toast(
        category.archived ? 'Categoría restaurada.' : 'Categoría archivada.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _catalog,
    builder: (context, _) {
      final theme = Theme.of(context);
      final canWrite = widget.workspace.canWrite;
      final all = _catalog.items;
      final words = normalizeText(_query)
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty);
      final shown = all
          .where(
            (c) =>
                c.archived == _archived &&
                (_kind == 'all' || c.kind == _kind) &&
                words.every((w) => normalizeText(c.name).contains(w)),
          )
          .toList();
      final pending = all
          .where((c) => !c.archived && needsPresentation(c))
          .length;
      return PistoRefresh(
        onRefresh: _catalog.load,
        child: ContentTransition(
          changeKey: (_kind, _archived, _query),
          offset: Offset.zero,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
            children: [
              // Título a la izquierda y «+» redondo a la derecha, en lugar de una
              // barra amarilla de ancho completo que dominaba la pantalla.
              ScreenTitle(
                'Categorías',
                subtitle:
                    '${widget.workspace.name} · ${canWrite ? 'Ingresos y gastos' : 'Solo lectura'}',
                trailing: canWrite
                    ? IconButton.filled(
                        tooltip: 'Nueva categoría',
                        onPressed: _busy || _catalog.error != null
                            ? null
                            : () => _edit(),
                        icon: const Icon(LucideIcons.plus),
                      )
                    : null,
              ),
              if (canWrite && pending > 0 && !_catalog.loading) ...[
                const SizedBox(height: 12),
                HintBanner(
                  title: pending == 1
                      ? '1 categoría sin icono propio'
                      : '$pending categorías sin icono propio',
                  message: 'Organízalas: te proponemos icono y color según su nombre.',
                  onTap: _busy ? null : _organize,
                ),
              ],
              if (!_catalog.loading &&
                  _catalog.error == null &&
                  all.isNotEmpty) ...[
                const SizedBox(height: 16),
                // Una sola línea que se desliza: «Archivadas» ya no cae sola a
                // un segundo renglón.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                      for (final (value, label) in const [
                        ('all', 'Todas'),
                        ('expense', 'Gastos'),
                        ('income', 'Ingresos'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _kind == value,
                          onSelected: (_) => setState(() => _kind = value),
                        ),
                      FilterChip(
                        avatar: const Icon(LucideIcons.archive, size: 16),
                        label: const Text('Archivadas'),
                        selected: _archived,
                        onSelected: (value) =>
                            setState(() => _archived = value),
                      ),
                    ],
                  ),
                ),
                if (all.length > 8) ...[
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      labelText: 'Buscar categoría',
                      prefixIcon: Icon(LucideIcons.search),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 8),
              if (_catalog.loading)
                // Las filas de categorías, mientras llegan.
                Semantics(
                  label: 'Cargando categorías',
                  liveRegion: true,
                  child: ExcludeSemantics(
                    child: SkeletonPanel(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                      child: Column(
                        children: [
                          for (var i = 0; i < 6; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  const Skeleton(height: 36, circle: true),
                                  const SizedBox(width: 12),
                                  Skeleton(width: 90.0 + (i % 3) * 34),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (_catalog.error != null)
                ErrorPanel(message: _catalog.error!, retry: _catalog.load)
              else if (all.isEmpty)
                EmptyState(
                  mascot: MascotPose.think,
                  title: 'Aún no tienes categorías',
                  message: 'Las categorías te dicen en qué gastas y de dónde viene tu dinero: comida, transporte, salario…',
                  actionLabel: canWrite ? 'Crear mi primera categoría' : null,
                  onAction: canWrite ? () => _edit() : null,
                )
              else if (shown.isEmpty)
                EmptyState(
                  compact: true,
                  title: _archived
                      ? 'No hay categorías archivadas'
                      : 'No hay categorías en este filtro',
                  message: _archived
                      ? 'Al archivar una categoría desaparece de las listas pero conserva su historial.'
                      : 'Prueba con otro tipo o quita la búsqueda.',
                )
              else ...[
                // Con «Todas», gastos e ingresos van en su propia sección.
                for (final (kind, label)
                    in _kind == 'all'
                        ? const [('expense', 'Gastos'), ('income', 'Ingresos')]
                        : [(_kind, null)]) ...[
                  if (label != null && shown.any((c) => c.kind == kind)) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                      child: Semantics(
                        header: true,
                        child: Text(
                          '$label · ${shown.where((c) => c.kind == kind).length}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                  // Cada sección en su tarjeta blanca, como los días de
                  // Movimientos.
                  for (final (index, category, last) in _indexed(
                    shown.where((c) => label == null || c.kind == kind),
                  ))
                    DayCard(
                      top: index == 0,
                      topGap: label == null,
                      bottom: last,
                      divider: index > 0,
                      child: Padding(
                        padding: EdgeInsets.only(top: index == 0 ? 6 : 0),
                        child: _CategoryRow(
                          category: category,
                          canWrite: canWrite,
                          busy: _busy,
                          onEdit: () => _edit(category),
                          onArchive: () => _archive(category),
                        ),
                      ),
                    ),
                ],
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '${shown.length} ${shown.length == 1 ? 'categoría' : 'categorías'}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Cada elemento con su posición y si es el último.
Iterable<(int, T, bool)> _indexed<T>(Iterable<T> items) {
  final list = items.toList();
  return [
    for (final (i, item) in list.indexed) (i, item, i == list.length - 1),
  ];
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.canWrite,
    required this.busy,
    required this.onEdit,
    required this.onArchive,
  });
  final Category category;
  final bool canWrite, busy;
  final VoidCallback onEdit, onArchive;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: canWrite && !category.archived && !busy ? onEdit : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 2, 6),
        child: Row(
          children: [
            Opacity(
              opacity: category.archived ? .5 : 1,
              child: CategoryDot(category: category, size: 42),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  // El tipo ya lo dice la sección; aquí solo lo que añade algo.
                  if (category.archived)
                    Text(
                      'Archivada',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (canWrite)
              PopupMenuButton<String>(
                tooltip: 'Acciones de ${category.name}',
                enabled: !busy,
                onSelected: (value) => value == 'edit' ? onEdit() : onArchive(),
                itemBuilder: (_) => [
                  if (!category.archived)
                    const PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(category.archived ? 'Restaurar' : 'Archivar'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
