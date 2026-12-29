import 'package:flutter/material.dart';

/// Pregunta antes de archivar. [note] dice lo que pasa en este caso concreto (que
/// el saldo de una cuenta sigue sumando); sin ella, lo de siempre.
Future<bool> confirmArchive(
  BuildContext context, {
  required String name,
  required String resource,
  String? note,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Archivar $resource'),
        content: Text(
          '¿Archivar «$name»? ${note ?? 'No se elimina el historial ni cambian los saldos.'} Podrás restaurarla después.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    ) ??
    false;
