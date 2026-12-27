import 'dart:io';

import 'package:path/path.dart' as p;

/// Espacio libre (en bytes) del disco donde está [path], o `null` si no se
/// puede saber (entonces no se bloquea la copia).
typedef FreeSpaceProvider = Future<int?> Function(String path);

Future<int?> systemFreeSpace(String path) async {
  try {
    var dir = p.normalize(p.absolute(path));
    while (!Directory(dir).existsSync()) {
      final parent = p.dirname(dir);
      if (parent == dir) break;
      dir = parent;
    }
    if (Platform.isWindows) {
      final root = p.rootPrefix(dir); // C:\
      if (root.length < 2 || root[1] != ':') return null; // ruta de red
      final r = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        "(New-Object System.IO.DriveInfo('${root[0]}')).AvailableFreeSpace"
      ]);
      return int.tryParse(r.stdout.toString().trim());
    }
    final r = await Process.run('df', ['-Pk', dir]);
    final lines = r.stdout.toString().trim().split('\n');
    if (lines.length < 2) return null;
    final cols = lines.last.trim().split(RegExp(r'\s+'));
    final kb = int.tryParse(cols.length > 3 ? cols[3] : '');
    return kb == null ? null : kb * 1024;
  } catch (_) {
    return null;
  }
}
