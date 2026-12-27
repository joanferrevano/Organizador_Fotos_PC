import 'dart:io';

import 'package:path/path.dart' as p;

import 'adb_locator.dart';

/// Abre scrcpy (ver la pantalla del móvil). Lo busca desde el ejecutable
/// de la app, igual que adb.
class ScrcpyLauncher {
  /// Devuelve el proceso lanzado (para poder cerrarlo en pruebas).
  static Future<Process> start({List<String> args = const ['--always-on-top', '--max-size=1920']}) async {
    final path = await AdbLocator.find(AdbTool.scrcpy);
    if (path == null) {
      throw Exception('No se encuentra scrcpy. Reinstala la app o copia la carpeta tools/adb.');
    }
    return Process.start(path, args,
        workingDirectory: p.dirname(path), mode: ProcessStartMode.detachedWithStdio);
  }
}
