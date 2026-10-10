import 'package:flutter/material.dart';

Future<bool> confirmArchive(
  BuildContext context, {
  required String name,
  required String resource,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Archivar $resource'),
        content: Text(
          '¿Archivar «$name»? No se elimina el historial ni cambian los saldos. Podrás restaurarla después.',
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
