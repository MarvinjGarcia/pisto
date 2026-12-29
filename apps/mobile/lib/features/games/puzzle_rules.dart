import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import 'game_widgets.dart';
import 'puzzle.dart';
import '../../core/widgets/pressable.dart';

/// Cómo se juega, en tres líneas, en su tarjeta blanca. La primera vez se abre
/// sola; a quien ya jugó le queda plegada, a un toque.
class PuzzleRules extends StatefulWidget {
  const PuzzleRules({super.key, required this.game, required this.open});
  final PuzzleGame game;
  final bool open;

  @override
  State<PuzzleRules> createState() => _PuzzleRulesState();
}

class _PuzzleRulesState extends State<PuzzleRules> {
  late bool _open = widget.open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final rules = switch (widget.game) {
      PuzzleGame.equilibrio => [
        (
          _Glyph.pair(colors.income, colors.negative),
          'Cada fila y cada columna lleva 3 ingresos y 3 gastos.',
        ),
        (
          _Glyph.icon(LucideIcons.ban, colors.negative),
          'Nunca tres iguales seguidos.',
        ),
        (
          _Glyph.ring(scheme.onSurface),
          'Las monedas con borde vienen dadas: esas no cambian.',
        ),
      ],
      PuzzleGame.ruta => [
        (
          _Glyph.number(scheme.onSurface, scheme.surface),
          'Empieza en la 1 y arrastra por casillas vecinas.',
        ),
        (
          _Glyph.icon(LucideIcons.listOrdered, scheme.primary),
          'Recoge las monedas en orden, sin saltarte ninguna.',
        ),
        (
          _Glyph.icon(LucideIcons.grid3x3, scheme.onSurfaceVariant),
          'Pasa por todas las casillas y termina en la última.',
        ),
      ],
    };
    return GameCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Semantics(
              button: true,
              expanded: _open,
              child: Sinks(
                child: InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Cómo se juega',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: _open ? .5 : 0,
                          duration: motionDuration(
                            context,
                            PistoMotion.standard,
                          ),
                          curve: PistoMotion.curve,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 20,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: motionDuration(context, PistoMotion.standard),
            curve: PistoMotion.curve,
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Column(
                      children: [
                        for (final (i, (glyph, text)) in rules.indexed)
                          Padding(
                            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 30,
                                  child: Center(child: glyph),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    text,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph._(this.kind, this.a, [this.b, this.icon]);
  const _Glyph.pair(Color a, Color b) : this._('pair', a, b);
  const _Glyph.icon(IconData icon, Color color)
    : this._('icon', color, null, icon);
  const _Glyph.ring(Color color) : this._('ring', color);
  const _Glyph.number(Color ink, Color paper) : this._('number', ink, paper);

  final String kind;
  final Color a;
  final Color? b;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    Widget dot(Color color, {Border? border, Widget? child}) => Container(
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: border,
      ),
      child: child,
    );
    return switch (kind) {
      'pair' => SizedBox(
        width: 28,
        height: 18,
        child: Stack(
          children: [
            Positioned(left: 0, child: dot(a)),
            Positioned(
              right: 0,
              child: dot(
                b!,
                border: Border.all(color: gameCardColor(context), width: 2),
              ),
            ),
          ],
        ),
      ),
      'ring' => dot(
        PistoColors.of(context).income,
        border: Border.all(color: a, width: 2.2),
      ),
      'number' => Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: a, shape: BoxShape.circle),
        child: Text(
          '1',
          style: TextStyle(color: b, fontSize: 11, fontWeight: FontWeight.w800),
        ),
      ),
      _ => Icon(icon, size: 18, color: a),
    };
  }
}
