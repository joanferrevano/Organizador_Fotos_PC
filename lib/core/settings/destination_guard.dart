import 'dart:io';

import 'package:path/path.dart' as p;

/// Comprueba que la carpeta de destino es segura: nunca dentro de un
/// proyecto de código (carpeta con `pubspec.yaml` o `.git`), nunca junto al
/// ejecutable de la app, y que se puede escribir en ella.
class DestinationGuard {
  final String? exeDir;

  DestinationGuard({String? exeDir})
      : exeDir = exeDir ?? p.dirname(Platform.resolvedExecutable);

  /// `null` si vale; si no, un mensaje en español normal.
  Future<String?> validate(String? path) async {
    if (path == null || path.trim().isEmpty) {
      return 'Elige una carpeta de destino.';
    }
    final dest = p.normalize(p.absolute(path));

    if (_inside(dest, exeDir)) {
      return 'Esa carpeta está dentro de la propia app. Elige otra, '
          'por ejemplo en Imágenes o en un disco externo.';
    }
    var dir = dest;
    while (true) {
      if (File(p.join(dir, 'pubspec.yaml')).existsSync() ||
          Directory(p.join(dir, '.git')).existsSync() ||
          File(p.join(dir, '.git')).existsSync()) {
        return 'Esa carpeta está dentro de un proyecto de código. Elige otra, '
            'por ejemplo en Imágenes o en un disco externo.';
      }
      final parent = p.dirname(dir);
      if (parent == dir) break;
      dir = parent;
    }

    try {
      await Directory(dest).create(recursive: true);
      final probe = File(p.join(
          dest, '.prueba_escritura_${DateTime.now().microsecondsSinceEpoch}'));
      await probe.writeAsString('x');
      await probe.delete();
    } catch (_) {
      return 'No se puede escribir en esa carpeta. Elige otra.';
    }
    return null;
  }

  static bool _inside(String path, String? dir) {
    if (dir == null) return false;
    final d = p.normalize(p.absolute(dir));
    return p.equals(path, d) || p.isWithin(d, path);
  }
}
