import 'package:flutter/material.dart';

import '../../core/widgets/tinted_dot.dart';
import 'category.dart';
import 'category_icons.dart';
import 'category_palette.dart';
import 'category_swatches.dart';
import 'icon_choices.dart';
import '../../core/motion/sheets.dart';

typedef CategoryStyle = ({String icon, String color});

/// Hoja para cambiar solo el icono y el color de una categoría (sin tocar su
/// nombre ni su tipo). Devuelve el estilo elegido o nulo si se cierra.
Future<CategoryStyle?> showCategoryStyleEditor(
  BuildContext context, {
  required String name,
  required String icon,
  required String color,
  required String kind,
}) => showPistoSheet<CategoryStyle>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _StyleEditor(name: name, icon: icon, color: color, kind: kind),
);

class _StyleEditor extends StatefulWidget {
  const _StyleEditor({
    required this.name,
    required this.icon,
    required this.color,
    required this.kind,
  });
  final String name, icon, color, kind;
  @override
  State<_StyleEditor> createState() => _StyleEditorState();
}

class _StyleEditorState extends State<_StyleEditor> {
  late String _icon = widget.icon, _color = widget.color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = categoryIconFor(_icon);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TintedDot(
                color: categoryColor(_color),
                icon: _icon == genericCategoryIcon ? null : info.icon,
                initial: widget.name.isEmpty
                    ? '?'
                    : String.fromCharCode(widget.name.runes.first)
                          .toUpperCase(),
                size: 52,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.name,
                  style: theme.textTheme.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Icono', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          IconChoices(
            selected: _icon,
            kind: widget.kind,
            color: categoryColor(_color),
            onSelected: (icon) => setState(() => _icon = icon),
          ),
          const SizedBox(height: 16),
          Text(
            'Color · ${paletteName(_color)}',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 4),
          SwatchGrid(
            selected: _color,
            onSelected: (hex) => setState(() => _color = hex),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (icon: _icon, color: _color)),
              child: const Text('Listo'),
            ),
          ),
        ],
      ),
    );
  }
}
