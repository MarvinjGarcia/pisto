import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/api/api_client.dart';
import 'package:money_manager/features/settings/settings_repository.dart';

import 'widget_test.dart' show FakeAuth;

class FakeSettings implements SettingsRepository {
  int profiles = 0, spaces = 0;
  bool fail = false;
  int reads = 0;

  /// Lo que hay en el servidor.
  ProfileSettings stored = const ProfileSettings('Marvin', 'UTC');
  Completer<ProfileSettings>? pending;
  List<String>? profileValues;
  @override
  Future<ProfileSettings> profile() async {
    reads++;
    return pending == null ? stored : pending!.future;
  }

  @override
  Future<void> saveProfile(String name, String timezone) async {
    if (fail) throw Exception('private error');
    profiles++;
    profileValues = [name, timezone];
    stored = ProfileSettings(name, timezone);
  }

  @override
  Future<WorkspaceSettings> saveWorkspace(
    String id,
    String name,
    String currency,
  ) async {
    spaces++;
    return WorkspaceSettings(name, currency);
  }
}

void main() {
  test(
    'settings HTTP contract only sends editable profile/workspace fields',
    () async {
      final auth = FakeAuth('user');
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        auth: auth,
        transport: MockClient((request) async {
          requests.add(request);
          expect(request.headers['Authorization'], 'Bearer synthetic-token');
          return http.Response(
            jsonEncode(
              request.method == 'GET'
                  ? {
                      'profile': {'display_name': 'Marvin', 'timezone': 'UTC'},
                    }
                  : {'name': 'Personal', 'base_currency': 'USD'},
            ),
            200,
          );
        }),
      );
      final repository = ApiSettingsRepository(api);
      expect((await repository.profile()).timezone, 'UTC');
      await repository.saveProfile('Marvin', 'America/Tegucigalpa');
      final space = await repository.saveWorkspace('one', 'Personal', 'USD');
      expect(space.currency, 'USD');
      expect(requests[1].method, 'PATCH');
      expect(requests[1].url.path, '/api/v1/me/settings');
      expect(jsonDecode(requests[1].body), {
        'displayName': 'Marvin',
        'timezone': 'America/Tegucigalpa',
      });
      expect(requests[2].url.path, '/api/v1/workspaces/one/settings');
      expect(jsonDecode(requests[2].body), {
        'name': 'Personal',
        'baseCurrency': 'USD',
      });
      api.dispose();
      await auth.events.close();
    },
  );
}
