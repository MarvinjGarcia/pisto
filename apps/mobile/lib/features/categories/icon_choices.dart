import 'package:flutter/material.dart';

import '../../core/widgets/tinted_dot.dart';
import 'category_icon_picker.dart';
import 'category_icons.dart';
import '../../core/widgets/pressable.dart';

/// Unos pocos iconos a la vista, los que van con el elegido, y «Más» para el
/// catálogo entero. Tocar uno no mueve los demás.
class IconChoices extends StatefulWidget {
  const IconChoices({
    super.key,
    required this.selected,
    required this.color,
    required this.onSelected,
    this.kind = 'expense',
    this.enabled = true,
  });
  final String selected, kind;
  final Color color;
  final ValueChanged<String> onSelected;
  final bool enabled;

  @override
  State<IconChoices> createState() => _IconChoicesState();
}

class _IconChoicesState extends State<IconChoices> {
  static const _most = 6;
  static const _common = {
    'expense': ['shopping-cart', 'utensils', 'house', 'car', 'heart', 'gift'],
    'income': [
      'briefcase-business',
      'banknote',
      'trending-up',
      'handshake',
      'gift',
      'piggy-bank',
    ],
  };
  late List<String> _icons = _around();

  /// El elegido delante y los de su grupo; sin uno propio, los más corrientes.
  List<String> _around() {
    final icon = widget.selected;
    if (icon == genericCategoryIcon) {
      return _common[widget.kind] ?? _common['expense']!;
    }
    final group = categoryIconFor(icon).group;
    return [
      icon,
      for (final entry in categoryIconCatalog)
        if (entry.group == group &&
            entry.id != icon &&
            entry.id != genericCategoryIcon)
          entry.id,
      // Un grupo corto se completa.
      for (final id in _common[widget.kind] ?? const <String>[])
        if (id != icon && categoryIconFor(id).group != group) id,
    ].take(_most).toList();
  }

  @override
  void didUpdateWidget(IconChoices old) {
    super.didUpdateWidget(old);
    final moved =
        widget.selected != old.selected && !_icons.contains(widget.selected);
    if (moved || widget.kind != old.kind) _icons = _around();
  }

  Future<void> _more() async {
    final icon = await showCategoryIconPicker(
      context,
      selected: widget.selected,
      color: widget.color,
    );
    if (icon != null && mounted) widget.onSelected(icon);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scheme = Theme.of(context).colorScheme;
      final fits = ((box.maxWidth - 64) / 52).floor().clamp(3, _most);
      var shown = _icons.take(fits).toList();
      // Uno tocado más allá de lo que cabe (al girar el teléfono) no se pierde.
      if (_icons.contains(widget.selected) &&
          !shown.contains(widget.selected)) {
        shown = [widget.selected, ...shown.take(fits - 1)];
      }
      return Row(
        children: [
          for (final id in shown)
            Semantics(
              button: true,
              selected: id == widget.selected,
              enabled: widget.enabled,
              label: 'Icono ${categoryIconFor(id).label}',
              excludeSemantics: true,
              onTap: widget.enabled ? () => widget.onSelected(id) : null,
              child: Sinks(
                child: InkResponse(
                  key: ValueKey('icon-$id'),
                  radius: 26,
                  onTap: widget.enabled ? () => widget.onSelected(id) : null,
                  child: Container(
                    width: 48,
                    height: 48,
                    margin: const EdgeInsets.only(right: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: id == widget.selected
                            ? scheme.onSurface
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: TintedDot(
                      color: widget.color,
                      icon: categoryIconFor(id).icon,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: TextButton(
              onPressed: widget.enabled ? _more : null,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Más', semanticsLabel: 'Más iconos'),
              ),
            ),
          ),
        ],
      );
    },
  );
}
