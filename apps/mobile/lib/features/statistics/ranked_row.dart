import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/pressable.dart';

/// Un renglón del desglose: su ficha, el nombre y el importe; debajo, una barra
/// que es su parte del total (39 % ocupa el 39 % de la pista) y, en pequeño, el
/// porcentaje y cuánto cambió.
class RankedRow extends StatelessWidget {
  const RankedRow({
    super.key,
    required this.leading,
    required this.name,
    required this.amount,
    required this.share,
    required this.ratio,
    required this.color,
    this.change,
    this.changeHint,
    this.strongChange = false,
    this.onTap,
  });
  final Widget leading;
  final String name, amount, share;

  /// Parte del total, de 0 a 1.
  final double ratio;
  final Color color;

  /// «L 860.00 menos»; sin él no hay con qué comparar. [changeHint] es la frase
  /// entera para el lector de pantalla.
  final String? change, changeHint;

  /// Es de lo que conviene fijarse (un gasto que subió): va en tinta.
  final bool strongChange;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = theme.textTheme.bodyMedium;
    final small = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: Sinks(
          scale: .97,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(PistoTokens.radiusSm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Ends(
                          start: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: base?.copyWith(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          end: Text(
                            amount,
                            maxLines: 1,
                            style: base?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        // Crece desde cero al aparecer, una sola vez.
                        ExcludeSemantics(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(
                                begin: reduceMotion(context) ? ratio : 0,
                                end: ratio,
                              ),
                              duration: motionDuration(
                                context,
                                const Duration(milliseconds: 700),
                              ),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, _) =>
                                  LinearProgressIndicator(
                                    value: value,
                                    minHeight: 5,
                                    color: color,
                                    backgroundColor: PistoColors.of(context)
                                        .surfaceMuted,
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        _Ends(
                          start: Text(share, maxLines: 1, style: small),
                          end: Text(
                            change ?? '',
                            semanticsLabel: changeHint,
                            maxLines: 1,
                            style: strongChange
                                ? small?.copyWith(
                                    color: scheme.onSurface,
                                    fontWeight: FontWeight.w800,
                                  )
                                : small,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dos textos en los extremos de un renglón. El de la derecha termina siempre en
/// el borde y, si es enorme (o la letra es grande), se encoge en vez de
/// desbordar.
class _Ends extends StatelessWidget {
  const _Ends({required this.start, required this.end});
  final Widget start, end;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Row(
      children: [
        Expanded(child: start),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * .62),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: end,
          ),
        ),
      ],
    ),
  );
}
