import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';

/// La tecla de borrar del [AmountKeypad].
const amountKeypadDelete = 'del';

ValueKey<String> amountKeypadKey(String key) =>
    ValueKey<String>('amount-key-$key');

/// El teclado numérico de la hoja de registro: tres columnas de teclas hundidas
/// (1–9, punto, 0 y borrar), como en el diseño. Cada toque vibra apenas y la
/// tecla se hunde un poco.
class AmountKeypad extends StatelessWidget {
  const AmountKeypad({super.key, required this.onKey, this.keyHeight = 48});
  final ValueChanged<String> onKey;

  /// El alto de cada tecla: quien dibuja la hoja lo ajusta a la pantalla.
  final double keyHeight;

  static const _keys = [
    '1', '2', '3', //
    '4', '5', '6',
    '7', '8', '9',
    '.', '0', amountKeypadDelete,
  ];

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < 4; row++)
        Padding(
          padding: EdgeInsets.only(top: row == 0 ? 0 : 8),
          child: Row(
            children: [
              for (var col = 0; col < 3; col++) ...[
                if (col > 0) const SizedBox(width: 8),
                Expanded(child: _Key(_keys[row * 3 + col], onKey, keyHeight)),
              ],
            ],
          ),
        ),
    ],
  );
}

class _Key extends StatefulWidget {
  const _Key(this.value, this.onKey, this.height);
  final String value;
  final ValueChanged<String> onKey;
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
    return AnimatedScale(
      scale: _down ? .94 : 1,
      duration: motionDuration(context, PistoMotion.fast),
      curve: PistoMotion.curve,
      child: Material(
        key: amountKeypadKey(widget.value),
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            Haptics.selection();
            widget.onKey(widget.value);
          },
          onHighlightChanged: (down) => setState(() => _down = down),
          child: SizedBox(
            height: widget.height,
            child: Center(
              child: delete
                  ? Icon(
                      LucideIcons.delete,
                      size: 22,
                      color: scheme.onSurface,
                      semanticLabel: 'Borrar',
                    )
                  : Text(
                      widget.value,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
