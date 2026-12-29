/// Los rompecabezas con partida del día.
enum PuzzleGame {
  equilibrio('Equilibrio', 'Equilibrio', '¡Cuadró!', PuzzleLevel.values),
  ruta('La ruta del pisto', 'La ruta', '¡Ruta completa!', [PuzzleLevel.normal]);

  const PuzzleGame(this.title, this.short, this.cheer, this.levels);
  final String title, cheer;

  /// El nombre donde hay poco sitio.
  final String short;

  /// Los niveles de sus partidas libres (la del día siempre es normal).
  final List<PuzzleLevel> levels;

  PuzzleGame get other => switch (this) {
    PuzzleGame.equilibrio => PuzzleGame.ruta,
    PuzzleGame.ruta => PuzzleGame.equilibrio,
  };
}

enum PuzzleLevel {
  facil('Fácil'),
  normal('Normal'),
  dificil('Difícil');

  const PuzzleLevel(this.label);
  final String label;
}

/// Una partida en curso: lo que la persona lleva puesto en el tablero.
abstract class PuzzleBoard {
  /// Pistas usadas en esta partida.
  int hints = 0;

  /// Ya se jugó algo.
  bool get moved;
  bool get canUndo;
  bool get solved;

  /// Cuánto lleva, de 0 a 1.
  double get progress;

  /// Para guardarla en el teléfono, con su tablero y sus deshacer.
  Map<String, Object> toJson();
}

/// Lo que se guarda para deshacer: las últimas jugadas.
const keptUndos = 100;

/// «sin pistas», «con 1 pista», «con 3 pistas».
String describeHints(int hints) => switch (hints) {
  0 => 'sin pistas',
  1 => 'con 1 pista',
  _ => 'con $hints pistas',
};
