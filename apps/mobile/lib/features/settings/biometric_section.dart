import 'package:flutter/material.dart';

import '../../core/auth/biometric_lock.dart';

class BiometricSection extends StatelessWidget {
  const BiometricSection({super.key});
  @override
  Widget build(BuildContext context) {
    final lock = BiometricScope.of(context);
    if (lock == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 24),
        Text('Seguridad', style: Theme.of(context).textTheme.titleMedium),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.fingerprint),
          title: const Text('Desbloquear con biometría'),
          subtitle: const Text(
            'Protege esta cuenta en este dispositivo al abrir Pisto y al volver a la app. Requiere biometría configurada en el teléfono.',
          ),
          value: lock.enabled,
          onChanged: lock.busy || !lock.ready ? null : lock.setEnabled,
        ),
        if (lock.message != null)
          Text(
            lock.message!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
