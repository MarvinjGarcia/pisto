import 'dart:convert';
import 'dart:typed_data';

import '../../core/api/api_client.dart';
import 'backup_files.dart';

class BackupPreview {
  BackupPreview(this.data);
  final Map<String, dynamic> data;
  String get id => data['previewId'] as String;
  DateTime get expires => DateTime.parse(data['expiresAt'] as String);
  List<Map<String, dynamic>> get accounts =>
      (data['accounts'] as List).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get categories =>
      (data['categories'] as List).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get samples =>
      (data['samples'] as List).cast<Map<String, dynamic>>();
  List<String> get warnings => (data['warnings'] as List).cast<String>();
  int get movements => data['movementCount'] as int;
  String? get existingWorkspace => data['existingWorkspaceId'] as String?;
}

abstract interface class BackupRepository {
  Future<BackupPreview> preview(
    String workspace,
    BackupFile file,
    String offset,
  );
  Future<String> confirm(String workspace, String preview, String name);
  Future<Uint8List> export(String workspace);
}

class ApiBackupRepository implements BackupRepository {
  ApiBackupRepository(this.api);
  final ApiClient api;
  String _path(String workspace) =>
      '/workspaces/${Uri.encodeComponent(workspace)}/imports';
  @override
  Future<BackupPreview> preview(
    String workspace,
    BackupFile file,
    String offset,
  ) async {
    if (file.bytes.isEmpty || file.bytes.length > maxBackupBytes) {
      throw const ApiException('Selecciona un respaldo válido de hasta 8 MB.');
    }
    return BackupPreview(
      await api.request(
        'POST',
        '${_path(workspace)}/preview',
        body: {
          'backupBase64': base64Encode(file.bytes),
          'dateOffset': file.native ? '+00:00' : offset,
        },
        showValidationMessage: true,
      ) as Map<String, dynamic>,
    );
  }

  @override
  Future<String> confirm(String workspace, String preview, String name) async {
    final result = await api.request(
      'POST',
      '${_path(workspace)}/confirm',
      body: {'previewId': preview, 'name': name, 'confirm': true},
      showValidationMessage: true,
    ) as Map<String, dynamic>;
    return result['workspaceId'] as String;
  }

  @override
  Future<Uint8List> export(String workspace) async {
    final data =
        await api.get('${_path(workspace)}/export') as Map<String, dynamic>;
    if (data['format'] != 'pisto' || data['version'] != 1) {
      throw const ApiException('El servidor no devolvió un respaldo válido.');
    }
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
    if (bytes.length > maxBackupBytes) {
      throw const ApiException(
        'El respaldo supera 8 MB. No se guardó parcialmente.',
      );
    }
    return bytes;
  }
}
