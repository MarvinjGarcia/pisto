import 'package:flutter/material.dart';

/// Pregunta antes de salir: un toque de más no debe dejar a nadie fuera de su
/// cuenta. Devuelve `true` si se confirma.
Future<bool> confirmSignOut(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: const Text(
          'Tus cuentas y movimientos siguen guardados en la nube. Para volver a entrar necesitas tu correo y tu contraseña.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    ) ??
    false;
