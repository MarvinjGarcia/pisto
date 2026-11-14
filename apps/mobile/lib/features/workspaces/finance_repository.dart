import '../../core/api/api_client.dart';
import '../categories/category.dart';

class Workspace {
  const Workspace({
    required this.id,
    required this.name,
    required this.currency,
    required this.role,
  });
  final String id, name, currency, role;
  bool get canWrite => ['owner', 'admin', 'member'].contains(role);
  factory Workspace.fromJson(Map<String, dynamic> value) => Workspace(
    id: value['id'] as String,
    name: value['name'] as String,
    currency: value['base_currency'] as String,
    role: value['role'] as String,
  );
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.currency,
    required this.balance,
    required this.included,
    required this.archived,
    this.kind = 'other',
    this.color,
    this.icon,
    this.cardDesign = 'plain',
  });
  final String id, name, currency;
  final String kind;
  final String cardDesign;

  final String? color, icon;
  final BigInt balance;
  final bool included, archived;
  factory Account.fromJson(Map<String, dynamic> value) => Account(
    id: value['id'] as String,
    name: value['name'] as String,
    currency: value['currency'] as String,
    balance: BigInt.parse(value['balance_minor'].toString()),
    included: value['include_in_total'] as bool,
    archived: value['archived_at'] != null,
    kind: value['kind'] as String? ?? 'other',
    color: value['color'] as String?,
    icon: value['icon'] as String?,
    cardDesign: value['card_design'] as String? ?? 'plain',
  );
}

abstract interface class FinanceRepository {
  Future<List<Workspace>> workspaces();
  Future<List<Account>> accounts(String workspaceId);
  Future<Account> saveAccount(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  });
  Future<Account> archiveAccount(String workspaceId, String id, bool archived);
  Future<List<Category>> categories(String workspaceId);
  Future<Category> saveCategory(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  });
  Future<Category> archiveCategory(
    String workspaceId,
    String id,
    bool archived,
  );
}

class ApiFinanceRepository implements FinanceRepository {
  ApiFinanceRepository(this.api);
  final ApiClient api;
  String _path(String workspace, String module) =>
      '/workspaces/${Uri.encodeComponent(workspace)}/$module';
  @override
  Future<Account> saveAccount(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async => Account.fromJson(
    await api.request(
      id == null ? 'POST' : 'PATCH',
      '${_path(workspaceId, 'accounts')}${id == null ? '' : '/${Uri.encodeComponent(id)}'}',
      body: data,
    ) as Map<String, dynamic>,
  );
  @override
  Future<Account> archiveAccount(
    String workspaceId,
    String id,
    bool archived,
  ) async => Account.fromJson(
    await api.request(
      'PATCH',
      '${_path(workspaceId, 'accounts')}/${Uri.encodeComponent(id)}/archive',
      body: {'archived': archived},
    ) as Map<String, dynamic>,
  );
  @override
  Future<List<Category>> categories(String workspaceId) async =>
      (await api.get('${_path(workspaceId, 'categories')}?status=all') as List)
          .map((item) => Category.fromJson(item as Map<String, dynamic>))
          .toList();
  @override
  Future<Category> saveCategory(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) async => Category.fromJson(
    await api.request(
      id == null ? 'POST' : 'PATCH',
      '${_path(workspaceId, 'categories')}${id == null ? '' : '/${Uri.encodeComponent(id)}'}',
      body: data,
    ) as Map<String, dynamic>,
  );
  @override
  Future<Category> archiveCategory(
    String workspaceId,
    String id,
    bool archived,
  ) async => Category.fromJson(
    await api.request(
      'PATCH',
      '${_path(workspaceId, 'categories')}/${Uri.encodeComponent(id)}/archive',
      body: {'archived': archived},
    ) as Map<String, dynamic>,
  );
  @override
  Future<List<Workspace>> workspaces() async {
    final data = await api.get('/me') as Map<String, dynamic>;
    return (data['workspaces'] as List)
        .map((item) => Workspace.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<Account>> accounts(String workspaceId) async {
    final data = await api.get(
      '/workspaces/${Uri.encodeComponent(workspaceId)}/accounts?status=all',
    ) as List;
    return data
        .map((item) => Account.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}

Map<String, BigInt> accountTotals(List<Account> accounts) {
  final result = <String, BigInt>{};
  for (final account in accounts) {
    if (account.included) {
      result[account.currency] =
          (result[account.currency] ?? BigInt.zero) + account.balance;
    }
  }
  return result;
}

String formatMoney(BigInt minor, String currency) {
  final absolute = minor.abs();
  final units = (absolute ~/ BigInt.from(100)).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${minor.isNegative ? '-' : ''}$units.${(absolute % BigInt.from(100)).toString().padLeft(2, '0')} $currency';
}
