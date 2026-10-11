import '../../core/api/api_client.dart';
import 'finance_repository.dart';

abstract interface class WorkspaceRepository {
  Future<Workspace> create(
    String operation,
    String name,
    String currency,
    bool defaults,
  );
  Future<void> update(String id, String name, String currency);
}

class ApiWorkspaceRepository implements WorkspaceRepository {
  ApiWorkspaceRepository(this.api);
  final ApiClient api;
  @override
  Future<Workspace> create(
    String operation,
    String name,
    String currency,
    bool defaults,
  ) async => Workspace.fromJson(
    await api.request(
      'POST',
      '/workspaces',
      body: {
        'operationId': operation,
        'name': name,
        'baseCurrency': currency,
        'defaultCategories': defaults,
      },
    ) as Map<String, dynamic>,
  );
  @override
  Future<void> update(String id, String name, String currency) async {
    await api.request(
      'PATCH',
      '/workspaces/${Uri.encodeComponent(id)}/settings',
      body: {'name': name, 'baseCurrency': currency},
    );
  }
}
