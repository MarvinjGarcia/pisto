import 'package:shared_preferences/shared_preferences.dart';

abstract interface class WorkspaceSelection {
  Future<String?> read(String user);
  Future<void> save(String user, String workspace);
}

class MemoryWorkspaceSelection implements WorkspaceSelection {
  final _values = <String, String>{};
  @override
  Future<String?> read(String user) async => _values[user];
  @override
  Future<void> save(String user, String workspace) async {
    _values[user] = workspace;
  }
}

class PrefsWorkspaceSelection implements WorkspaceSelection {
  final _prefs = SharedPreferencesAsync();
  String _key(String user) => 'pisto.workspace.$user';
  @override
  Future<String?> read(String user) async {
    try {
      return await _prefs.getString(_key(user));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String user, String workspace) async {
    try {
      await _prefs.setString(_key(user), workspace);
    } catch (_) {
      /* Convenience only. */
    }
  }
}
