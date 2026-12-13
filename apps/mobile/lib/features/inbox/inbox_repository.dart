import '../../core/api/api_client.dart';

/// Nombre que se muestra de cada banco o servicio que manda avisos.
const providerNames = {
  'bac': 'BAC',
  'promerica': 'Promerica',
  'ficohsa': 'Ficohsa',
  'atlantida': 'Atlántida',
  'kash': 'Kash',
};

/// Un aviso del banco que todavía no es un movimiento: Pisto lo leyó del
/// correo y espera a que la persona lo confirme o lo descarte.
class PendingMovement {
  PendingMovement(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get provider => data['provider'] as String;
  String get providerName => providerNames[provider] ?? provider;

  /// 'expense', 'income' o 'transfer' (cuando el aviso es entre cuentas propias).
  String get kind => data['kind'] as String;
  BigInt get amountMinor => BigInt.parse(data['amount_minor'].toString());
  String get currency => data['currency'] as String;
  DateTime get occurred =>
      DateTime.parse(data['occurred_at'] as String).toLocal();
  String get description => data['description'] as String? ?? '';

  /// Últimos 4 dígitos de la tarjeta o cuenta del banco.
  String? get instrument => data['instrument'] as String?;
  String? get suggestedAccountId => data['suggested_account_id'] as String?;

  /// Un movimiento ya anotado que se parece (mismo importe, fecha cercana).
  Map<String, dynamic>? get duplicate =>
      data['duplicate'] as Map<String, dynamic>?;

  /// Otro aviso pendiente del mismo pago (Kash y la tarjeta con que se pagó).
  String? get relatedId => data['related_id'] as String?;

  /// «BAC ••7131».
  String get source =>
      instrument == null ? providerName : '$providerName ••$instrument';
}

/// Una llave de avisos activa (solo se ve su final).
class NoticeKey {
  NoticeKey(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get hint => data['hint'] as String;
  DateTime get created =>
      DateTime.parse(data['created_at'] as String).toLocal();
  DateTime? get lastUsed => switch (data['last_used_at']) {
    final String value => DateTime.parse(value).toLocal(),
    _ => null,
  };
}

abstract interface class InboxRepository {
  Future<List<PendingMovement>> pending(String workspace);

  /// Guarda el movimiento con el mismo id del aviso: repetirlo con los mismos
  /// datos no lo duplica (seguro tras una respuesta incierta).
  Future<void> confirm(String workspace, String id, Map<String, Object?> data);
  Future<void> discard(String workspace, String id);

  /// Deshace «Descartar»: el aviso vuelve a quedar por confirmar.
  Future<void> restore(String workspace, String id);
  Future<List<NoticeKey>> keys(String workspace);

  /// Crea una llave; devuelve la llave completa, que no se vuelve a mostrar.
  Future<String> createKey(String workspace);
  Future<void> revokeKey(String workspace, String id);
}

class ApiInboxRepository implements InboxRepository {
  ApiInboxRepository(this.api);
  final ApiClient api;
  String _path(String workspace) =>
      '/workspaces/${Uri.encodeComponent(workspace)}';

  @override
  Future<List<PendingMovement>> pending(String workspace) async {
    final data = await api.get(
      '${_path(workspace)}/pending-movements',
    ) as Map<String, dynamic>;
    return [
      for (final item in data['items'] as List)
        PendingMovement(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> confirm(
    String workspace,
    String id,
    Map<String, Object?> data,
  ) async {
    await api.request(
      'POST',
      '${_path(workspace)}/pending-movements/${Uri.encodeComponent(id)}/confirm',
      body: data,
    );
  }

  @override
  Future<void> discard(String workspace, String id) async {
    await api.request(
      'POST',
      '${_path(workspace)}/pending-movements/${Uri.encodeComponent(id)}/discard',
    );
  }

  @override
  Future<void> restore(String workspace, String id) async {
    await api.request(
      'POST',
      '${_path(workspace)}/pending-movements/${Uri.encodeComponent(id)}/restore',
    );
  }

  @override
  Future<List<NoticeKey>> keys(String workspace) async {
    final data = await api.get(
      '${_path(workspace)}/notice-keys',
    ) as Map<String, dynamic>;
    return [
      for (final item in data['items'] as List)
        NoticeKey(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<String> createKey(String workspace) async {
    final data = await api.request(
      'POST',
      '${_path(workspace)}/notice-keys',
    ) as Map<String, dynamic>;
    return data['key'] as String;
  }

  @override
  Future<void> revokeKey(String workspace, String id) async {
    await api.request(
      'POST',
      '${_path(workspace)}/notice-keys/${Uri.encodeComponent(id)}/revoke',
    );
  }
}
