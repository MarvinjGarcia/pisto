import 'package:flutter/material.dart';

/// El título de un grupo de opciones en Apariencia y Seguridad («Tema», «Tu
/// acceso»…).
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      // Aparte: si no, se junta con lo de alrededor y se lee fuera de orden.
      container: true,
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
    ),
  );
}

/// Una frase de apoyo, en gris.
class GroupNote extends StatelessWidget {
  const GroupNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}
