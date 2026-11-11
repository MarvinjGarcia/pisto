import 'package:flutter/material.dart';

import '../../core/text.dart';
import 'movement_repository.dart';

/// Una nota más larga que esto es una frase, no un detalle que se repita
/// («Netflix», «Uber»): no se ofrece como sugerencia.
const maxSuggestedNoteLength = 24;

/// Cuántas sugerencias se ofrecen a la vez.
const maxNoteSuggestions = 6;

/// La nota sin espacios de más y en una sola línea.
String _tidy(String note) => note.trim().replaceAll(RegExp(r'\s+'), ' ');

/// La nota como se compara: sin mayúsculas, tildes ni espacios de más. «netflix»
/// y «Netflix » son la misma.
String noteKey(String note) => normalizeText(_tidy(note));

class _Seen {
  _Seen(this.text, this.last);
  String text;
  DateTime last;
  int count = 0;
}

/// Los detalles que ya escribiste en movimientos del mismo tipo y categoría,
/// los más repetidos primero (y, a igualdad, los más recientes).
///
/// Es lo más cercano a una subcategoría sin tocar la base de datos: elegir
/// «Streaming» ofrece «Netflix», «Spotify»… porque así los anotaste antes. Cada
/// nota se cuenta una vez por movimiento y se muestra con la grafía más
/// reciente. Los movimientos anulados no cuentan. En una transferencia, que no
/// tiene categoría, salen las notas de otras transferencias.
List<String> noteSuggestions(
  Iterable<Movement> history, {
  required String kind,
  required String? categoryId,
  int limit = maxNoteSuggestions,
}) {
  if (kind != 'transfer' && categoryId == null) return const [];
  final seen = <String, _Seen>{};
  for (final movement in history) {
    if (movement.cancelled || movement.kind != kind) continue;
    if (movement.data['category_id'] != categoryId) continue;
    final text = _tidy(movement.note);
    if (text.isEmpty || text.length > maxSuggestedNoteLength) continue;
    final entry = seen.putIfAbsent(
      noteKey(text),
      () => _Seen(text, movement.occurred),
    );
    entry.count++;
    if (movement.occurred.isAfter(entry.last)) {
      entry.last = movement.occurred;
      entry.text = text;
    }
  }
  final ordered = seen.values.toList()
    ..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      if (byCount != 0) return byCount;
      final byDate = b.last.compareTo(a.last);
      return byDate != 0
          ? byDate
          : noteKey(a.text).compareTo(noteKey(b.text));
    });
  return [for (final entry in ordered.take(limit)) entry.text];
}

/// Qué sugerencias mostrar según lo que ya hay escrito. Con la nota vacía, o
/// igual a una sugerencia (para poder cambiar de opinión), salen todas; a medio
/// escribir, solo las que contienen lo escrito, como un autocompletado.
List<String> matchingNoteSuggestions(List<String> suggestions, String typed) {
  final needle = noteKey(typed);
  if (needle.isEmpty || suggestions.any((s) => noteKey(s) == needle)) {
    return suggestions;
  }
  return [
    for (final suggestion in suggestions)
      if (noteKey(suggestion).contains(needle)) suggestion,
  ];
}

/// Fila de sugerencias justo encima de la nota: un toque la rellena y otro la
/// quita. Va en una sola línea desplazable para que la hoja no crezca. No dibuja
/// nada si no hay sugerencias que ofrecer.
class NoteSuggestionChips extends StatelessWidget {
  const NoteSuggestionChips({
    super.key,
    required this.suggestions,
    required this.note,
    required this.onChanged,
  });

  /// Todas las sugerencias de la categoría; aquí se filtran según [note].
  final List<String> suggestions;

  /// Lo que hay escrito en la nota ahora mismo.
  final String note;

  /// `null` si la persona quita la sugerencia que había elegido; `onChanged`
  /// también es `null` mientras el formulario está bloqueado.
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final visible = matchingNoteSuggestions(suggestions, note);
    if (visible.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final chosen = noteKey(note);
    // La separación va aquí dentro para que, sin sugerencias, no quede un hueco
    // suelto.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Anotado antes',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final suggestion in visible)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(suggestion),
                      showCheckmark: false,
                      selected: noteKey(suggestion) == chosen,
                      onSelected: onChanged == null
                          ? null
                          : (selected) =>
                                onChanged!(selected ? suggestion : null),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
