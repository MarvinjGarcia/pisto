import '../../core/api/api_client.dart';

const movementNames = {
  'expense': 'Gasto',
  'income': 'Ingreso',
  'transfer': 'Transferencia',
  'opening_balance': 'Saldo inicial',
};

class Movement {
  Movement(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get kind => data['kind'] as String;
  String get note => data['note'] as String? ?? '';
  bool get cancelled => data['deleted_at'] != null;
  DateTime get occurred =>
      DateTime.parse(data['occurred_at'] as String).toLocal();
  List<Map<String, dynamic>> get entries =>
      (data['entries'] as List).cast<Map<String, dynamic>>();
}

class MovementPage {
  MovementPage(Map<String, dynamic> data)
    : items = (data['items'] as List)
          .map((item) => Movement(item as Map<String, dynamic>))
          .toList(),
      total = data['total'] as int,
      summary = (data['summary'] as List).cast<Map<String, dynamic>>();

  /// Varias páginas del servidor en una sola.
  const MovementPage.of({
    required this.items,
    required this.total,
    required this.summary,
  });
  final List<Movement> items;
  final int total;
  final List<Map<String, dynamic>> summary;

  /// Lo que entró y lo que salió en una moneda, las dos en positivo. Las
  /// transferencias no cuentan: el dinero solo cambió de cuenta.
  MoneyFlow flowIn(String currency) {
    final row = summary.where((s) => s['currency'] == currency).firstOrNull;
    BigInt read(String key) =>
        row == null ? BigInt.zero : BigInt.parse(row[key].toString()).abs();
    return (income: read('income_minor'), expense: read('expense_minor'));
  }
}

typedef MoneyFlow = ({BigInt income, BigInt expense});

abstract interface class MovementRepository {
  Future<MovementPage> movements(String workspace, Map<String, String> filters);
  /// Devuelve el id de lo guardado, para poder deshacerlo (null si el servidor no
  /// lo dijo).
  Future<String?> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  });
  Future<void> cancelMovement(String workspace, String id);

  /// Deshace una anulación: el movimiento vuelve a contar en los saldos.
  /// Repetirlo no hace nada (es seguro reintentar tras una respuesta incierta).
  Future<void> restoreMovement(String workspace, String id);
  Future<List<Map<String, dynamic>>> revisions(String workspace, String id);

  /// Notas cortas ya escritas en movimientos activos de ese tipo y categoría, las
  /// más usadas primero. El servidor las calcula sobre todo el historial. En una
  /// transferencia no hay categoría: [categoryId] va vacío.
  Future<List<String>> noteSuggestions(
    String workspace, {
    required String kind,
    String? categoryId,
  });
}

class ApiMovementRepository implements MovementRepository {
  ApiMovementRepository(this.api);
  final ApiClient api;
  String path(String workspace) =>
      '/workspaces/${Uri.encodeComponent(workspace)}/transactions';
  @override
  Future<MovementPage> movements(
    String workspace,
    Map<String, String> filters,
  ) async => MovementPage(
    await api.get(
      '${path(workspace)}?${Uri(queryParameters: {'limit': '25', ...filters}).query}',
    ) as Map<String, dynamic>,
  );
  @override
  Future<String?> saveMovement(
    String workspace,
    Map<String, Object?> data, {
    String? id,
  }) async {
    final saved = await api.request(
      id == null ? 'POST' : 'PATCH',
      '${path(workspace)}${id == null ? '' : '/${Uri.encodeComponent(id)}'}',
      body: data,
    );
    return saved is Map ? saved['id'] as String? : null;
  }

  @override
  Future<void> cancelMovement(String workspace, String id) async {
    await api.request(
      'POST',
      '${path(workspace)}/${Uri.encodeComponent(id)}/cancel',
    );
  }

  @override
  Future<void> restoreMovement(String workspace, String id) async {
    await api.request(
      'POST',
      '${path(workspace)}/${Uri.encodeComponent(id)}/restore',
    );
  }

  @override
  Future<List<Map<String, dynamic>>> revisions(
    String workspace,
    String id,
  ) async => (await api.get(
    '${path(workspace)}/${Uri.encodeComponent(id)}/revisions',
  ) as List).cast<Map<String, dynamic>>();

  @override
  Future<List<String>> noteSuggestions(
    String workspace, {
    required String kind,
    String? categoryId,
  }) async {
    final query = Uri(
      queryParameters: {'kind': kind, 'categoryId': ?categoryId},
    ).query;
    final data =
        await api.get('${path(workspace)}/note-suggestions?$query')
            as Map<String, dynamic>;
    return [
      for (final item in data['items'] as List)
        (item as Map<String, dynamic>)['note'] as String,
    ];
  }
}
