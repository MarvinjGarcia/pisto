import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/biometric_lock.dart';
import 'settings_section.dart';

class BiometricSection extends StatelessWidget {
  const BiometricSection({super.key});
  @override
  Widget build(BuildContext context) {
    final lock = BiometricScope.of(context);
    if (lock == null) return const SizedBox.shrink();
    return SettingsSection(
      icon: LucideIcons.lock,
      title: 'Seguridad',
      subtitle: 'Quién puede abrir Pisto en este teléfono.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Desbloquear con biometría'),
            subtitle: const Text(
              'Pide tu huella o tu rostro al abrir Pisto y al volver a ella. Necesita la biometría activada en el teléfono.',
            ),
            value: lock.enabled,
            onChanged: lock.busy || !lock.ready ? null : lock.setEnabled,
          ),
          if (lock.message != null)
            Text(
              lock.message!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }
}
