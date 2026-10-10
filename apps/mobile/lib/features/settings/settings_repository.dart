import '../../core/api/api_client.dart';

class ProfileSettings {
  const ProfileSettings(this.displayName, this.timezone);
  final String displayName, timezone;
}

class WorkspaceSettings {
  const WorkspaceSettings(this.name, this.currency);
  final String name, currency;
}

abstract interface class SettingsRepository {
  Future<ProfileSettings> profile();
  Future<void> saveProfile(String name, String timezone);
  Future<WorkspaceSettings> saveWorkspace(
    String id,
    String name,
    String currency,
  );
}

class ApiSettingsRepository implements SettingsRepository {
  ApiSettingsRepository(this.api);
  final ApiClient api;
  @override
  Future<ProfileSettings> profile() async {
    final identity = await api.get('/me') as Map<String, dynamic>;
    final profile = identity['profile'] as Map<String, dynamic>?;
    return ProfileSettings(
      profile?['display_name'] as String? ?? '',
      profile?['timezone'] as String? ?? 'America/Tegucigalpa',
    );
  }

  @override
  Future<void> saveProfile(String name, String timezone) async {
    await api.request(
      'PATCH',
      '/me/settings',
      body: {'displayName': name, 'timezone': timezone},
    );
  }

  @override
  Future<WorkspaceSettings> saveWorkspace(
    String id,
    String name,
    String currency,
  ) async {
    final value = await api.request(
      'PATCH',
      '/workspaces/${Uri.encodeComponent(id)}/settings',
      body: {'name': name, 'baseCurrency': currency},
    ) as Map<String, dynamic>;
    return WorkspaceSettings(
      value['name'] as String,
      value['base_currency'] as String,
    );
  }
}
