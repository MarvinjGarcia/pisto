import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.g.dart';
import 'pressable.dart';

/// Campo que muestra un valor y, al tocarlo, abre un selector (una hoja con
/// lista o buscador). Se ve como un campo de formulario pero no es un
/// `TextFormField`, así que no se escribe en él.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.leading,
    this.helper,
  });
  final String label, value;
  final Widget? leading;
  final String? helper;

  /// Nulo desactiva el campo (por ejemplo mientras se guarda).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: '$label: $value',
    excludeSemantics: true,
    child: Sinks(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            // Las explicaciones son frases enteras: que se lean, no que se corten.
            helperMaxLines: 3,
            enabled: onTap != null,
            suffixIcon: const Icon(LucideIcons.chevronDown),
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
