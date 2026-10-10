import 'package:flutter/material.dart';

import '../../core/catalog_controller.dart';
import '../../core/widgets/archive_confirmation.dart';
import '../../core/widgets/error_panel.dart';
import '../workspaces/finance_repository.dart';
import 'category.dart';
import 'category_form.dart';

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
  String _status = 'active', _kind = 'all';
  bool _editing = false;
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

  Future<void> _edit([Category? category]) async {
    if (_busy || !widget.workspace.canWrite || category?.archived == true) {
      return;
    }
    setState(() => _editing = true);
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CategoryForm(
        workspace: widget.workspace,
        repository: widget.repository,
        category: category,
      ),
    );
    if (!mounted) return;
    setState(() => _editing = false);
    await _catalog.load();
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Categoría guardada.')));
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            category.archived
                ? 'Categoría restaurada.'
                : 'Categoría archivada.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _catalog,
    builder: (context, _) {
      final categories = _catalog.items
          .where(
            (c) =>
                (_status == 'all' || (_status == 'archived') == c.archived) &&
                (_kind == 'all' || c.kind == _kind),
          )
          .toList();
      return RefreshIndicator(
        onRefresh: _catalog.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Categorías',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              '${widget.workspace.name} · ${widget.workspace.canWrite ? 'Ingresos y gastos' : 'Solo lectura'}',
            ),
            const SizedBox(height: 16),
            if (widget.workspace.canWrite)
              FilledButton.icon(
                onPressed: _busy || _catalog.error != null
                    ? null
                    : () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('Nueva categoría'),
              ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: const [
                DropdownMenuItem(value: 'active', child: Text('Activas')),
                DropdownMenuItem(value: 'archived', child: Text('Archivadas')),
                DropdownMenuItem(value: 'all', child: Text('Todas')),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _status = value!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: const [
                DropdownMenuItem(
                  value: 'all',
                  child: Text('Ingresos y gastos'),
                ),
                DropdownMenuItem(value: 'expense', child: Text('Gastos')),
                DropdownMenuItem(value: 'income', child: Text('Ingresos')),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _kind = value!),
            ),
            const SizedBox(height: 16),
            if (_catalog.loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_catalog.error != null)
              ErrorPanel(message: _catalog.error!, retry: _catalog.load)
            else ...[
              if (categories.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No hay categorías en este filtro.'),
                ),
              for (final category in categories)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              categoryIcons[category.icon]?.$2 ??
                                  Icons.label_outline,
                              color: categoryColor(category.color),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                category.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${category.kind == 'income' ? 'Ingreso' : 'Gasto'} · ${category.archived ? 'Archivada' : 'Activa'}',
                        ),
                        if (widget.workspace.canWrite)
                          Wrap(
                            spacing: 8,
                            children: [
                              if (!category.archived)
                                TextButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _edit(category),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Editar'),
                                ),
                              TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _archive(category),
                                icon: Icon(
                                  category.archived
                                      ? Icons.unarchive_outlined
                                      : Icons.archive_outlined,
                                ),
                                label: Text(
                                  category.archived ? 'Restaurar' : 'Archivar',
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}
