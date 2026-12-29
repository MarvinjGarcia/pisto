import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/tinted_dot.dart';
import 'category_icons.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/motion/sheets.dart';
import '../../core/widgets/pressable.dart';

/// Hoja con los 69 iconos agrupados y un buscador. Devuelve el identificador
/// elegido o nulo si se cierra sin elegir. [color] solo sirve para que los
/// iconos se vean con el color que tendrá la categoría.
Future<String?> showCategoryIconPicker(
  BuildContext context, {
  required String? selected,
  required Color color,
}) => showPistoSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _IconPickerSheet(selected: selected, color: color),
);

class _IconPickerSheet extends StatefulWidget {
  const _IconPickerSheet({required this.selected, required this.color});
  final String? selected;
  final Color color;
  @override
  State<_IconPickerSheet> createState() => _IconPickerSheetState();
}

class _IconPickerSheetState extends State<_IconPickerSheet> {
  String _query = '';

  Widget _tile(CategoryIconInfo entry) {
    final chosen = entry.id == widget.selected;
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: chosen,
      label: entry.label,
      child: Sinks(
        child: InkWell(
          borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
          onTap: () => Navigator.pop(context, entry.id),
          child: SizedBox(
            width: 72,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: ExcludeSemantics(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          PistoTokens.radiusXl,
                        ),
                        border: Border.all(
                          color: chosen
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: TintedDot(
                          color: widget.color,
                          icon: entry.icon,
                          size: 46,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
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
    final searching = _query.trim().isNotEmpty;
    final results = searchCategoryIcons(_query);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Elegir icono', style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  labelText: 'Buscar icono',
                  hintText: 'Por ejemplo: gasolina, farmacia, café',
                  prefixIcon: Icon(LucideIcons.search),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: searching && results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No hay iconos para «${_query.trim()}». Prueba con otra palabra.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                      children: [
                        if (searching)
                          Wrap(children: [for (final e in results) _tile(e)])
                        else
                          for (final group in categoryIconGroups) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 14, 6, 4),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  group,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                            Wrap(
                              children: [
                                for (final e in categoryIconCatalog)
                                  if (e.group == group) _tile(e),
                              ],
                            ),
                          ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
