import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/amount_input.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/widgets/pressable.dart';

/// La tecla de borrar del [AmountKeypad].
const amountKeypadDelete = 'del';

/// Mantener pulsada la de borrar: deja el importe vacío.
const amountKeypadClear = 'clear';

ValueKey<String> amountKeypadKey(String key) =>
    ValueKey<String>('amount-key-$key');

/// Lo que queda en el campo del importe tras tocar una tecla de [AmountKeypad]:
/// escribe donde está el cursor (o en lugar de lo seleccionado) y pasa por el
/// mismo [formatter] que un teclado físico. El mismo valor si no cambia nada.
TextEditingValue applyAmountKey(
  TextEditingValue old,
  String key, {
  GroupedAmountFormatter formatter = const GroupedAmountFormatter(),
}) {
  if (key == amountKeypadClear) {
    return old.text.isEmpty
        ? old
        : const TextEditingValue(selection: TextSelection.collapsed(offset: 0));
  }
  final at = old.selection.isValid
      ? old.selection
      : TextSelection.collapsed(offset: old.text.length);
  var start = at.start, typed = key;
  final end = at.end;
  if (key == amountKeypadDelete) {
    typed = '';
    if (start == end) start = (start - 1).clamp(0, end);
  }
  final next = formatter.formatEditUpdate(
    old,
    TextEditingValue(
      text: old.text.replaceRange(start, end, typed),
      selection: TextSelection.collapsed(offset: start + typed.length),
    ),
  );
  if (next.text == old.text) return old;
  // El cursor queda tras lo escrito: a su derecha, las mismas cifras de antes.
  var right = ungroupAmount(old.text.substring(end)).length;
  var caret = next.text.length;
  while (caret > 0 && right > 0) {
    caret--;
    if (next.text[caret] != ',') right--;
  }
  return next.copyWith(selection: TextSelection.collapsed(offset: caret));
}

/// El teclado numérico de la hoja de registro: tres columnas (1–9, punto, 0 y
/// borrar), solo las cifras sobre el papel, sin cajas. Cada toque vibra apenas,
/// la cifra se hunde un poco y se ilumina su sitio.
class AmountKeypad extends StatelessWidget {
  const AmountKeypad({super.key, required this.onKey, this.keyHeight = 48});

  /// Null mientras se guarda: se ve apagado y no se mueve nada de sitio.
  final ValueChanged<String>? onKey;

  /// El alto de cada tecla: quien dibuja la hoja lo ajusta a la pantalla.
  final double keyHeight;

  static const _keys = [
    '1', '2', '3', //
    '4', '5', '6',
    '7', '8', '9',
    '.', '0', amountKeypadDelete,
  ];

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: onKey == null ? .35 : 1,
    duration: motionDuration(context, PistoMotion.fast),
    child: Column(
      children: [
        for (var row = 0; row < 4; row++)
          Row(
            children: [
              for (var col = 0; col < 3; col++)
                Expanded(child: _Key(_keys[row * 3 + col], onKey, keyHeight)),
            ],
          ),
      ],
    ),
  );
}

class _Key extends StatefulWidget {
  const _Key(this.value, this.onKey, this.height);
  final String value;
  final ValueChanged<String>? onKey;
  final double height;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final delete = widget.value == amountKeypadDelete;
    final onKey = widget.onKey;
    return Semantics(
      container: true,
      button: true,
      enabled: onKey != null,
      label: delete
          ? 'Borrar'
          : widget.value == '.'
          ? 'Punto decimal'
          : widget.value,
      child: Sinks(
        child: Material(
          key: amountKeypadKey(widget.value),
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onKey == null
                ? null
                : () {
                    Haptics.selection();
                    onKey(widget.value);
                  },
            onLongPress: onKey == null || !delete
                ? null
                : () {
                    Haptics.selection();
                    onKey(amountKeypadClear);
                  },
            onHighlightChanged: (down) => setState(() => _down = down),
            child: SizedBox(
              height: widget.height,
              child: AnimatedScale(
                scale: _down ? .82 : 1,
                duration: motionDuration(context, PistoMotion.fast),
                curve: PistoMotion.curve,
                child: Center(
                  child: ExcludeSemantics(
                    child: delete
                        ? Icon(
                            LucideIcons.delete,
                            size: 24,
                            color: scheme.onSurface,
                          )
                        : Text(
                            widget.value,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 25,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
