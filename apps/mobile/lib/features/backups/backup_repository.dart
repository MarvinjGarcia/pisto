import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import 'backup_files.dart';

class BackupPreview {
  BackupPreview(this.data, {DateTime? receivedAt})
    : receivedAt = receivedAt ?? DateTime.now();
  final Map<String, dynamic> data;

  /// Cuándo llegó, con el reloj de este teléfono.
  final DateTime receivedAt;

  /// Lo que la guarda el servidor. Se cuenta desde que llegó y no con la hora de
  /// caducidad que manda: con el reloj del teléfono adelantado parecería caducada
  /// siempre. Si va justo, se pide otra: medio minuto de margen.
  static const life = Duration(minutes: 15);
  DateTime get freshUntil => receivedAt.add(life);
  bool expired(DateTime now) =>
      now.isAfter(freshUntil.subtract(const Duration(seconds: 30)));
  String get id => data['previewId'] as String;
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

/// Lo que devuelve la pantalla de Respaldos al traer uno: su espacio, y si ya
/// estaba desde antes.
class ImportedBackup {
  const ImportedBackup(this.workspace, {this.existed = false});
  final String workspace;
  final bool existed;
}

/// El servidor ya no guarda esa revisión (caducó o se reinició): hay que analizar
/// el archivo otra vez.
bool previewGone(Object error) =>
    error is ApiException &&
    error.status == 400 &&
    error.message.contains('caducada');

/// No se sabe si llegó a hacerse: no hubo respuesta, o el servidor falló a medias.
bool outcomeUnknown(Object error) =>
    error is! ApiException || error.status == null || error.status! >= 500;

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
  ApiBackupRepository(this.api, {this.now = DateTime.now});
  final ApiClient api;
  final DateTime Function() now;

  /// Las revisiones que el servidor sigue guardando. Solo admite dos por persona,
  /// así que volver a mirar el mismo archivo (cambiar la hora y arrepentirse, salir
  /// y entrar) usa la que ya se tiene en vez de gastar otra.
  final _kept = <_KeptPreview>[];

  /// «Tienes dos vistas previas abiertas», dicho con la hora en que se podrá.
  ApiException _tooMany() {
    final next = _kept.isEmpty
        ? null
        : _kept
              .map((kept) => kept.preview.freshUntil)
              .reduce((a, b) => a.isBefore(b) ? a : b);
    return ApiException(
      next == null
          ? 'Ya revisaste dos respaldos seguidos. Podrás revisar otro en unos 15 minutos.'
          : 'Ya revisaste dos respaldos seguidos. Podrás revisar otro a las ${formatTime(next.add(const Duration(minutes: 1)))}',
      status: 400,
    );
  }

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
    final sent = file.native ? '+00:00' : offset;
    _kept.removeWhere((kept) => kept.preview.expired(now()));
    for (final kept in _kept) {
      if (!kept.used &&
          kept.workspace == workspace &&
          kept.offset == sent &&
          listEquals(kept.bytes, file.bytes)) {
        return kept.preview;
      }
    }
    final Object? data;
    try {
      data = await api.request(
        'POST',
        '${_path(workspace)}/preview',
        body: {'backupBase64': base64Encode(file.bytes), 'dateOffset': sent},
        showValidationMessage: true,
      );
    } on ApiException catch (error) {
      if (error.status == 400 && error.message.contains('dos vistas previas')) {
        throw _tooMany();
      }
      rethrow;
    }
    final preview = BackupPreview(
      data! as Map<String, dynamic>,
      receivedAt: now(),
    );
    _kept.add(_KeptPreview(workspace, sent, file.bytes, preview));
    return preview;
  }

  @override
  Future<String> confirm(String workspace, String preview, String name) async {
    try {
      final result = await api.request(
        'POST',
        '${_path(workspace)}/confirm',
        body: {'previewId': preview, 'name': name, 'confirm': true},
        showValidationMessage: true,
      ) as Map<String, dynamic>;
      // El servidor la guarda igual hasta que caduque, pero ya no dice la verdad:
      // ese respaldo ahora sí tiene un espacio.
      for (final kept in _kept) {
        if (kept.preview.id == preview) kept.used = true;
      }
      return result['workspaceId'] as String;
    } catch (error) {
      if (previewGone(error)) {
        _kept.removeWhere((kept) => kept.preview.id == preview);
      }
      rethrow;
    }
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

class _KeptPreview {
  _KeptPreview(this.workspace, this.offset, this.bytes, this.preview);
  final String workspace, offset;
  final Uint8List bytes;
  final BackupPreview preview;

  /// Ya se creó su espacio.
  bool used = false;
}
