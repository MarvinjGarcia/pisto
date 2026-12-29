import 'package:flutter/material.dart';

import 'equilibrio/equilibrio_puzzle.dart';
import 'equilibrio/equilibrio_view.dart';
import 'puzzle.dart';
import 'ruta/ruta_puzzle.dart';
import 'ruta/ruta_view.dart';

/// Un tablero que se puede jugar. Sirve en su pantalla y en la espera del
/// arranque ([compact]).
abstract class PuzzleBoardView extends StatefulWidget {
  const PuzzleBoardView({
    super.key,
    required this.onChanged,
    required this.onWon,
    required this.onCelebrated,
    this.compact = false,
  });

  /// El de [board].
  factory PuzzleBoardView.of(
    PuzzleBoard board, {
    Key? key,
    required VoidCallback onChanged,
    required VoidCallback onWon,
    required VoidCallback onCelebrated,
    bool compact = false,
  }) => switch (board) {
    final EquilibrioBoard board => EquilibrioBoardView(
      key: key,
      board: board,
      onChanged: onChanged,
      onWon: onWon,
      onCelebrated: onCelebrated,
      compact: compact,
    ),
    final RutaBoard board => RutaBoardView(
      key: key,
      board: board,
      onChanged: onChanged,
      onWon: onWon,
      onCelebrated: onCelebrated,
      compact: compact,
    ),
    _ => throw UnsupportedError('Sin tablero para ${board.runtimeType}'),
  };

  /// Después de cada jugada (para el reloj, los botones de afuera y guardarla).
  final VoidCallback onChanged;

  /// En cuanto queda resuelto: aquí se anota la victoria.
  final VoidCallback onWon;

  /// Cuando terminó la celebración: aquí se enseña el resultado.
  final VoidCallback onCelebrated;
  final bool compact;
}

/// Lo que se le pide a un tablero desde los botones de abajo.
abstract class PuzzleBoardViewState<T extends PuzzleBoardView>
    extends State<T> {
  /// Deshace la última jugada.
  void undo();

  /// Da una pista y dice por qué.
  void hint();
}
