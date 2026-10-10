/// Filtros con los que se abre Movimientos al llegar desde una gráfica
/// (por ejemplo, tocar una categoría de Estadísticas).
class MovementsPreset {
  const MovementsPreset({
    this.kind,
    this.categoryId,
    this.accountId,
    this.from,
    this.to,
  });
  final String? kind, categoryId, accountId;

  /// Fechas civiles locales, ambas incluidas.
  final DateTime? from, to;
}
