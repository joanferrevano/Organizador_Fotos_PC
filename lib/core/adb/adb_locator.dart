import 'dart:io';

import 'package:path/path.dart' as p;

enum AdbTool { adb, scrcpy }

/// Busca adb y scrcpy partiendo del EJECUTABLE de la app, no del directorio
/// actual:
///  1. `<carpeta del exe>/tools/adb/` (lo copia el build de Windows y Linux),
///  2. subiendo desde el exe y desde el directorio actual hasta encontrar
///     `external/adb/<sistema>/` (para `flutter run` y los tests),
///  3. el PATH del sistema.
class AdbLocator {
  static String get platformDir => Platform.isWindows ? 'windows' : 'linux';

  static String fileName(AdbTool tool) {
    final base = tool == AdbTool.adb ? 'adb' : 'scrcpy';
    return Platform.isWindows ? '$base.exe' : base;
  }

  static final Map<AdbTool, String?> _cache = {};

  static Future<String?> find(
    AdbTool tool, {
    String? exeDir,
    String? cwd,
    bool useCache = true,
    bool searchPath = true,
  }) async {
    final usingDefaults = exeDir == null && cwd == null && searchPath;
    if (usingDefaults && useCache && _cache[tool] != null) return _cache[tool];

    final name = fileName(tool);
    final exe = exeDir ?? p.dirname(Platform.resolvedExecutable);
    final dir = cwd ?? Directory.current.path;

    final candidates = <String>[
      p.join(exe, 'tools', 'adb', name),
      ..._walkUp(exe, name),
      ..._walkUp(dir, name),
    ];

    String? found;
    for (final c in candidates) {
      if (await File(c).exists()) {
        found = c;
        break;
      }
    }

    if (found == null && searchPath) {
      try {
        final r = await Process.run(
            Platform.isWindows ? 'where' : 'which', [name.replaceAll('.exe', '')]);
        if (r.exitCode == 0) {
          final first = r.stdout.toString().split(RegExp(r'\r?\n')).first.trim();
          if (first.isNotEmpty) found = first;
        }
      } catch (_) {}
    }

    if (found != null && !Platform.isWindows) {
      try {
        await Process.run('chmod', ['+x', found]);
      } catch (_) {}
    }
    if (usingDefaults) _cache[tool] = found;
    return found;
  }

  static Iterable<String> _walkUp(String start, String name) sync* {
    var current = p.normalize(p.absolute(start));
    for (var i = 0; i < 8; i++) {
      yield p.join(current, 'external', 'adb', platformDir, name);
      final parent = p.dirname(current);
      if (parent == current) break;
      current = parent;
    }
  }
}
