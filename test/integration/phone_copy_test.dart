// Prueba REAL con un móvil conectado. Solo LEE del móvil y copia a una
// carpeta temporal del PC. Si no hay móvil (o no está autorizado, o ya no
// existen los archivos de ejemplo) cada prueba se salta sola, sin fallar.
// Para forzar que no se ejecute: SKIP_PHONE_TESTS=1
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/adb/adb_service.dart';
import 'package:photo_organizer_pc/core/copy/safe_copier.dart';

const _wa = '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media';
const _camera = '/storage/emulated/0/DCIM/Camera';

void main() {
  late Directory dest;
  late ADBService adb;
  var phoneReady = false;

  setUpAll(() async {
    if (Platform.environment['SKIP_PHONE_TESTS'] != null) return;
    try {
      phoneReady = (await ADBService().deviceInfo()).isReady;
    } catch (_) {
      phoneReady = false;
    }
  });

  setUp(() {
    dest = Directory.systemTemp.createTempSync('phone_copy_');
    adb = ADBService();
  });
  tearDown(() => dest.deleteSync(recursive: true));

  /// Devuelve la entrada del móvil o null (y marca la prueba como saltada).
  Future<RemoteEntry?> find(String dir, String name) async {
    if (!phoneReady) {
      markTestSkipped('No hay móvil conectado y autorizado.');
      return null;
    }
    final entries = await adb.listDir(dir);
    for (final e in entries ?? const <RemoteEntry>[]) {
      if (e.name == name) return e;
    }
    markTestSkipped('En el móvil ya no existe $dir/$name.');
    return null;
  }

  bool ready() {
    if (phoneReady) return true;
    markTestSkipped('No hay móvil conectado y autorizado.');
    return false;
  }

  test('móvil listo y carpetas de WhatsApp (con espacios) detectadas', () async {
    if (!ready()) return;
    final info = await adb.deviceInfo();
    stdout.writeln('móvil: ${info.status} ${info.model}');
    expect(info.isReady, isTrue);
    expect(await adb.checkDirectoryExists('$_wa/WhatsApp Images'), isTrue);
    expect(await adb.checkDirectoryExists('$_wa/WhatsApp Video'), isTrue);
    expect(await adb.checkDirectoryExists('$_wa/WhatsApp Inexistente'), isFalse);
    stdout.writeln('SD detectada: ${await adb.detectSDCameraPath()}');
  });

  test('copia real de una imagen de WhatsApp (ruta con espacios) y no la repite', () async {
    final e = await find('$_wa/WhatsApp Images', 'IMG-20260122-WA0020.jpg');
    if (e == null) return;
    final copier = SafeCopier(adb);
    Future<CopyOutcome> go() => copier.copyFile(
        remotePath: '$_wa/WhatsApp Images/${e.name}',
        remoteSize: e.size,
        remoteModified: e.modified,
        destDir: dest.path,
        name: e.name);
    final first = await go();
    expect(first.kind, CopyKind.copied, reason: '${first.message} ${first.detail}');
    final f = File(first.path!);
    expect(f.lengthSync(), e.size);
    stdout.writeln('WhatsApp: ${p.basename(f.path)} ${f.lengthSync()} B, fecha ${f.lastModifiedSync()}');
    expect((await go()).kind, CopyKind.skipped);
    expect(dest.listSync().length, 1);
  });

  test('copia real de un vídeo lv_0_… (26 MB): tamaño y fecha', () async {
    final e = await find(_camera, 'lv_0_20260628175344.mp4');
    if (e == null) return;
    final o = await SafeCopier(adb).copyFile(
        remotePath: '$_camera/${e.name}',
        remoteSize: e.size,
        remoteModified: e.modified,
        destDir: p.join(dest.path, '2026', '06 - Junio'),
        name: e.name);
    expect(o.kind, CopyKind.copied, reason: '${o.message} ${o.detail}');
    expect(File(o.path!).lengthSync(), e.size);
    stdout.writeln('lv_0: ${o.path} ${e.size} B, fecha ${File(o.path!).lastModifiedSync()}');
  });

  test('archivo que no existe: falla con mensaje y no deja nada', () async {
    if (!ready()) return;
    final o = await SafeCopier(adb).copyFile(
        remotePath: '$_camera/NO_EXISTE.jpg',
        remoteSize: 10,
        remoteModified: null,
        destDir: dest.path,
        name: 'NO_EXISTE.jpg');
    expect(o.kind, CopyKind.failed);
    stdout.writeln('mensaje: ${o.message} | detalle: ${o.detail}');
    expect(dest.listSync(), isEmpty);
  });

  test('cancelar un vídeo de 102 MB a mitad: sin temporal ni archivo final', () async {
    final e = await find(_camera, 'lv_0_20261009193940.mp4');
    if (e == null) return;
    final token = CancelToken();
    Future.delayed(const Duration(milliseconds: 120), token.cancel);
    final o = await SafeCopier(adb).copyFile(
        remotePath: '$_camera/${e.name}',
        remoteSize: e.size,
        remoteModified: e.modified,
        destDir: dest.path,
        name: e.name,
        cancel: token);
    stdout.writeln('resultado: ${o.kind}, restos en destino: ${dest.listSync()}');
    expect(o.kind, CopyKind.cancelled);
    expect(dest.listSync(), isEmpty);
  });

  test('pullFile (compatibilidad) con ruta con espacios', () async {
    if (await find('$_wa/WhatsApp Images', 'IMG-20260122-WA0020.jpg') == null) return;
    final out = await adb.pullFile(
        '$_wa/WhatsApp Images/IMG-20260122-WA0020.jpg', p.join(dest.path, 'x.jpg'));
    expect(File(out).existsSync(), isTrue);
  });
}
