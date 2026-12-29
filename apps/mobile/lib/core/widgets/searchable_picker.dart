import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../text.dart';
import '../motion/sheets.dart';

/// Una opción de [showSearchablePicker]. [search] reúne los textos por los que
/// se puede encontrar (nombre, país, código…).
class PickerItem<T> {
  const PickerItem({
    required this.value,
    required this.title,
    this.subtitle,
    this.search = '',
  });
  final T value;
  final String title;
  final String? subtitle;
  final String search;
}

/// Lista con buscador en una hoja inferior. Devuelve el valor elegido o nulo
/// si se cierra sin elegir.
Future<T?> showSearchablePicker<T>(
  BuildContext context, {
  required String title,
  required List<PickerItem<T>> items,
  T? selected,
  String searchLabel = 'Buscar',
}) => showPistoSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _PickerSheet<T>(
    title: title,
    items: items,
    selected: selected,
    searchLabel: searchLabel,
  ),
);

class _PickerSheet<T> extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.items,
    required this.selected,
    required this.searchLabel,
  });
  final String title, searchLabel;
  final List<PickerItem<T>> items;
  final T? selected;
  @override
  State<_PickerSheet<T>> createState() => _PickerSheetState<T>();
}

class _PickerSheetState<T> extends State<_PickerSheet<T>> {
  String _query = '';

  List<PickerItem<T>> get _visible {
    final words = normalizeText(_query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    if (words.isEmpty) return widget.items;
    return [
      for (final item in widget.items)
        if (words.every(
          (word) => normalizeText(
            '${item.title} ${item.subtitle ?? ''} ${item.search}',
          ).contains(word),
        ))
          item,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = _visible;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(widget.title, style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: widget.searchLabel,
                  prefixIcon: const Icon(LucideIcons.search),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Nada coincide con «$_query».',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final item = visible[index];
                        final chosen = item.value == widget.selected;
                        return ListTile(
                          title: Text(item.title),
                          subtitle: item.subtitle == null
                              ? null
                              : Text(item.subtitle!),
                          selected: chosen,
                          trailing: chosen
                              ? const Icon(LucideIcons.check)
                              : null,
                          onTap: () => Navigator.pop(context, item.value),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
