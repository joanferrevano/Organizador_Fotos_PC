import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'adb_locator.dart';

/// Abre scrcpy (ver la pantalla del móvil). Lo busca desde el ejecutable
/// de la app, igual que adb. Solo deja UNA ventana abierta.
class ScrcpyLauncher {
  static Process? _running;

  /// Hay una ventana del móvil abierta ahora mismo.
  static bool get isOpen => _running != null;

  /// Devuelve el proceso lanzado (para poder cerrarlo en pruebas).
  /// Si ya hay una ventana abierta no lanza otra y devuelve esa.
  /// Si scrcpy se cierra enseguida con un error, lo lanza como excepción.
  static Future<Process> start({
    List<String> args = const ['--always-on-top', '--max-size=1920'],
    Duration checkAfter = const Duration(seconds: 2),
  }) async {
    final running = _running;
    if (running != null) return running;

    final path = await AdbLocator.find(AdbTool.scrcpy);
    if (path == null) {
      throw Exception('No se encuentra scrcpy. Reinstala la app o copia la carpeta tools/adb.');
    }
    final proc = await Process.start(path, args, workingDirectory: p.dirname(path));
    _running = proc;
    final err = StringBuffer();
    proc.stdout.drain<void>();
    proc.stderr.transform(utf8.decoder).listen((t) {
      if (err.length < 4000) err.write(t);
    });
    unawaited(proc.exitCode.then((_) {
      if (identical(_running, proc)) _running = null;
    }));

    final early = await Future.any<int?>([
      proc.exitCode,
      Future<int?>.delayed(checkAfter, () => null),
    ]);
    if (early != null && early != 0) {
      throw Exception(err.toString().trim().isEmpty
          ? 'scrcpy se cerró con el código $early.'
          : err.toString().trim());
    }
    return proc;
  }
}
