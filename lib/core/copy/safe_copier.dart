import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../adb/adb_client.dart';
import 'copy_models.dart';
import 'free_space.dart';

enum CopyKind { copied, skipped, failed, cancelled }

class CopyOutcome {
  final CopyKind kind;

  /// Ruta final en el PC (copiado) o del archivo idéntico que ya estaba (saltado).
  final String? path;

  /// Mensaje en español normal. Nulo si todo fue bien.
  final String? message;

  /// Texto técnico para el desplegable de detalles.
  final String? detail;

  /// El móvil ya no responde: no tiene sentido seguir con el resto.
  final bool deviceGone;

  /// Problema del PC (disco lleno, carpeta que ya no está, sin permiso):
  /// hay que parar toda la copia.
  final StopReason? stop;

  const CopyOutcome(this.kind,
      {this.path, this.message, this.detail, this.deviceGone = false, this.stop});
}

/// Copia UN archivo del móvil al PC sin riesgo:
///  * copia a un archivo temporal `.nombre.<n>.part` en la carpeta destino,
///  * mira el código de salida de adb y que el tamaño coincida,
///  * solo entonces le pone el nombre final,
///  * nunca sobrescribe: si ya existe uno idéntico lo salta; si el nombre
///    coincide pero no el contenido, guarda los dos (`nombre (2).ext`),
///  * si falla o se cancela, borra únicamente su temporal.
///
/// "Idéntico" = mismo tamaño y misma fecha (con 61 s de margen, porque
/// `ls -l` del móvil solo da minutos). Es una comprobación barata; no lee
/// el contenido de los vídeos.
class SafeCopier {
  final AdbClient adb;
  final Duration timeTolerance;
  final FreeSpaceProvider freeSpace;

  /// Escribe y borra un archivo de prueba en la carpeta (se puede cambiar en tests).
  final Future<void> Function(String dir) writeProbe;

  SafeCopier(this.adb,
      {this.timeTolerance = const Duration(seconds: 61),
      FreeSpaceProvider? freeSpace,
      Future<void> Function(String dir)? writeProbe})
      : freeSpace = freeSpace ?? systemFreeSpace,
        writeProbe = writeProbe ?? _defaultProbe;

  static Future<void> _defaultProbe(String dir) async {
    final f = File(p.join(dir, '.prueba_${DateTime.now().microsecondsSinceEpoch}'));
    await f.writeAsString('x');
    await f.delete();
  }

  static const stopMessages = {
    StopReason.diskFull:
        'No queda espacio en el disco de destino. Libera espacio o elige otra carpeta.',
    StopReason.destinationMissing:
        'La carpeta de destino ya no está disponible. Comprueba que el disco '
            'sigue conectado o elige otra carpeta.',
    StopReason.noPermission:
        'No se puede escribir en la carpeta de destino. Elige otra carpeta.',
  };

  CopyOutcome _stopped(StopReason r, Object? detail) => CopyOutcome(CopyKind.failed,
      message: stopMessages[r], detail: detail?.toString(), stop: r);

  /// Mira si el fallo viene del PC (disco, carpeta, permisos). `null` si no.
  Future<StopReason?> _diagnose(String destDir, int neededBytes,
      {Object? error, String? adbError}) async {
    final text = '${error ?? ''} ${adbError ?? ''}'.toLowerCase();
    final code = error is FileSystemException ? error.osError?.errorCode : null;
    if (text.contains('no space left') ||
        text.contains('disk full') ||
        text.contains('no hay suficiente espacio') ||
        code == 112 ||
        code == 28) {
      return StopReason.diskFull;
    }
    if (code == 3 || code == 15 || code == 21 || code == 53 || code == 67 || code == 2) {
      return StopReason.destinationMissing;
    }
    if (code == 5 || code == 13 || code == 30) return StopReason.noPermission;
    if (!await Directory(destDir).exists()) return StopReason.destinationMissing;
    try {
      await writeProbe(destDir);
    } catch (e) {
      final c = e is FileSystemException ? e.osError?.errorCode : null;
      if (c == 112 || c == 28) return StopReason.diskFull;
      return StopReason.noPermission;
    }
    try {
      final free = await freeSpace(destDir);
      if (free != null && neededBytes > 0 && free < neededBytes) return StopReason.diskFull;
    } catch (_) {}
    return null;
  }

  Future<CopyOutcome> copyFile({
    required String remotePath,
    required int remoteSize,
    required DateTime? remoteModified,
    required String destDir,
    required String name,
    CancelToken? cancel,
    void Function(int bytesDone)? onBytes,
  }) async {
    if (cancel?.isCancelled ?? false) {
      return const CopyOutcome(CopyKind.cancelled);
    }

    try {
      await Directory(destDir).create(recursive: true);
    } catch (e) {
      final why = await _diagnose(destDir, remoteSize, error: e);
      if (why != null) return _stopped(why, e);
      return CopyOutcome(CopyKind.failed,
          message: 'No se puede crear la carpeta de destino. Elige otra.',
          detail: '$e');
    }

    // 1. ¿Ya existe algo con ese nombre?
    var attempt = 1;
    while (true) {
      final candidate = File(p.join(destDir, _numbered(name, attempt)));
      if (!await candidate.exists()) break;
      if (await _isIdentical(candidate, remoteSize, remoteModified)) {
        return CopyOutcome(CopyKind.skipped, path: candidate.path);
      }
      attempt++;
      if (attempt > 9999) {
        return const CopyOutcome(CopyKind.failed,
            message: 'Hay demasiados archivos con el mismo nombre.');
      }
    }

    // 2. Copia al temporal.
    final temp = File(p.join(
        destDir, '.${_numbered(name, attempt)}.${DateTime.now().microsecondsSinceEpoch}.part'));
    Timer? poll;
    if (onBytes != null) {
      poll = Timer.periodic(const Duration(milliseconds: 250), (_) async {
        try {
          if (await temp.exists()) onBytes(await temp.length());
        } catch (_) {}
      });
    }

    PullResult result;
    try {
      result = await adb.pull(remotePath, temp.path, cancel: cancel);
    } catch (e) {
      result = PullResult(ok: false, error: '$e');
    } finally {
      poll?.cancel();
    }

    if (result.cancelled || (cancel?.isCancelled ?? false)) {
      await _deleteTemp(temp);
      return const CopyOutcome(CopyKind.cancelled);
    }
    if (!result.ok) {
      await _deleteTemp(temp);
      if (!result.deviceGone) {
        final why = await _diagnose(destDir, remoteSize, adbError: result.error);
        if (why != null) return _stopped(why, result.error);
      }
      return CopyOutcome(CopyKind.failed,
          message: adbErrorMessage(result.error),
          detail: result.error,
          deviceGone: result.deviceGone);
    }

    // 3. Comprobar el tamaño.
    final int copied;
    try {
      copied = await temp.length();
    } catch (e) {
      await _deleteTemp(temp);
      return CopyOutcome(CopyKind.failed,
          message: 'El archivo copiado no se encuentra en el disco.',
          detail: '$e');
    }
    if (remoteSize >= 0 && copied != remoteSize) {
      await _deleteTemp(temp);
      return CopyOutcome(CopyKind.failed,
          message: 'La copia quedó incompleta y se ha descartado.',
          detail: 'Tamaño esperado $remoteSize B, copiado $copied B.');
    }

    // 4. Conservar la fecha original si adb no la dejó puesta.
    if (remoteModified != null) {
      try {
        final lm = await temp.lastModified();
        if (lm.difference(remoteModified).abs() > timeTolerance) {
          await temp.setLastModified(remoteModified);
        }
      } catch (_) {}
    }

    // 5. Nombre final sin pisar nada (se vuelve a mirar por si apareció otro).
    while (true) {
      final target = File(p.join(destDir, _numbered(name, attempt)));
      if (await target.exists()) {
        if (await _isIdentical(target, remoteSize, remoteModified)) {
          await _deleteTemp(temp);
          return CopyOutcome(CopyKind.skipped, path: target.path);
        }
        attempt++;
        continue;
      }
      try {
        await temp.rename(target.path);
        return CopyOutcome(CopyKind.copied, path: target.path);
      } catch (e) {
        await _deleteTemp(temp);
        final why = await _diagnose(destDir, remoteSize, error: e);
        if (why != null) return _stopped(why, e);
        return CopyOutcome(CopyKind.failed,
            message: 'No se pudo guardar el archivo en la carpeta de destino.',
            detail: '$e');
      }
    }
  }

  /// Ruta del archivo ya copiado en [destDir] que es idéntico al del móvil
  /// (`nombre`, `nombre (2)`…), o `null` si no hay ninguno. No copia nada.
  Future<String?> findIdentical({
    required String destDir,
    required String name,
    required int remoteSize,
    required DateTime? remoteModified,
  }) async {
    for (var n = 1; n <= 9999; n++) {
      final candidate = File(p.join(destDir, _numbered(name, n)));
      if (!await candidate.exists()) return null;
      if (await _isIdentical(candidate, remoteSize, remoteModified)) {
        return candidate.path;
      }
    }
    return null;
  }

  Future<bool> _isIdentical(
      File local, int remoteSize, DateTime? remoteModified) async {
    try {
      if (await local.length() != remoteSize) return false;
      if (remoteModified == null) return true;
      final lm = await local.lastModified();
      return lm.difference(remoteModified).abs() <= timeTolerance;
    } catch (_) {
      return false;
    }
  }

  /// Borra solo el temporal de esta copia.
  Future<void> _deleteTemp(File temp) async {
    try {
      if (await temp.exists()) await temp.delete();
    } catch (_) {}
  }

  /// `IMG_1.jpg` → `IMG_1.jpg`, `IMG_1 (2).jpg`, `IMG_1 (3).jpg`…
  static String _numbered(String name, int n) {
    if (n <= 1) return name;
    final ext = p.extension(name);
    final base = name.substring(0, name.length - ext.length);
    return '$base ($n)$ext';
  }
}
