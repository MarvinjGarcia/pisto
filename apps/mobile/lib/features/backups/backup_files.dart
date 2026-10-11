import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

const maxBackupBytes = 8 * 1024 * 1024;

class BackupFile {
  const BackupFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
  bool get native => name.toLowerCase().endsWith('.pisto.json');
}

abstract interface class BackupFiles {
  Future<BackupFile?> pick();
  Future<bool> save(String name, Uint8List bytes);
}

class DeviceBackupFiles implements BackupFiles {
  @override
  Future<BackupFile?> pick() async {
    // Unknown .mmbackup MIME types are frequently hidden by Android filters.
    // Allow any file in the system picker, then validate name and bounded bytes.
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return null;
    final name = file.name.toLowerCase();
    if (!name.endsWith('.mmbackup') && !name.endsWith('.pisto.json')) {
      throw const FormatException('Selecciona un .mmbackup o .pisto.json.');
    }
    final size = file.lengthSync() ?? await file.length();
    if (size != null && size > maxBackupBytes) {
      throw const FormatException('El respaldo debe ser de hasta 8 MB.');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (builder.length + chunk.length > maxBackupBytes) {
        throw const FormatException('El respaldo debe ser de hasta 8 MB.');
      }
      builder.add(chunk);
    }
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) throw const FormatException('El archivo está vacío.');
    return BackupFile(file.name, bytes);
  }

  @override
  Future<bool> save(String name, Uint8List bytes) async =>
      await FilePicker.saveFile(
        dialogTitle: 'Guardar respaldo de Pisto',
        fileName: name,
        bytes: bytes,
      ) !=
      null;
}
