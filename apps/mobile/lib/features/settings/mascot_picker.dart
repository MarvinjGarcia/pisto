import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/mascot/mascot.dart';
import '../../core/motion/haptics.dart';
import '../../core/widgets/pressable.dart';

/// Clave de cada opción del selector (para las pruebas). `null` es «Ninguna».
ValueKey<String> mascotOptionKey(MascotKind? kind) =>
    ValueKey<String>('mascot-${kind?.name ?? 'none'}');

/// Elegir quién acompaña en los estados vacíos, los errores y las
/// celebraciones: Bony, Barrito, Guara o nadie. La elegida saluda al tocarla.
class MascotPicker extends StatelessWidget {
  const MascotPicker({super.key, this.store});

  /// Sin él, la de la app.
  final MascotStore? store;

  @override
  Widget build(BuildContext context) {
    final source = store ?? MascotStore.instance;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) {
        final current = source.kind;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final kind in [...MascotKind.values, null]) ...[
                  if (kind != MascotKind.values.first) const SizedBox(width: 8),
                  Expanded(
                    child: _Option(
                      key: mascotOptionKey(kind),
                      kind: kind,
                      selected: current == kind,
                      onTap: () {
                        if (current == kind) return;
                        Haptics.selection();
                        source.choose(kind);
                      },
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              current == null
                  ? 'Sin mascota: los avisos quedan solo con texto.'
                  : '${current.label}: ${current.description}. Aparece cuando '
                        'no hay datos, si algo falla y al celebrar.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.kind,
    required this.selected,
    required this.onTap,
  });
  final MascotKind? kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = kind?.label ?? 'Ninguna';
    return Semantics(
      button: true,
      selected: selected,
      label: 'Mascota $label',
      excludeSemantics: true,
      onTap: onTap,
      child: Sinks(
        child: Material(
          color: scheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: selected ? scheme.onSurface : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
              child: Column(
                children: [
                  SizedBox.square(
                    dimension: 60,
                    child: kind == null
                        ? Icon(
                            LucideIcons.ban,
                            size: 30,
                            color: scheme.onSurfaceVariant,
                          )
                        : PistoMascot(
                            // Al elegirla vuelve a montarse y saluda.
                            key: ValueKey('${kind!.name}-$selected'),
                            kind: kind,
                            pose: MascotPose.hello,
                            size: 60,
                            animate: selected,
                          ),
                  ),
                  const SizedBox(height: 6),
                  // Con letra grande se encoge, entero; todas igual de altas.
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(18),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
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
