// Prueba REAL con un móvil conectado. Solo LEE del móvil y copia a una
// carpeta temporal del PC. Se ejecuta con:
//   PHONE_TESTS=1 flutter test test/integration/phone_copy_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/adb/adb_service.dart';
import 'package:photo_organizer_pc/core/copy/safe_copier.dart';

const _wa = '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media';
const _camera = '/storage/emulated/0/DCIM/Camera';

void main() {
  final skip = Platform.environment['PHONE_TESTS'] == null
      ? 'Pon PHONE_TESTS=1 y conecta el móvil'
      : false;
  late Directory dest;
  late ADBService adb;

  setUp(() {
    dest = Directory.systemTemp.createTempSync('phone_copy_');
    adb = ADBService();
  });
  tearDown(() => dest.deleteSync(recursive: true));

  test('móvil listo y carpetas de WhatsApp (con espacios) detectadas', () async {
    final info = await adb.deviceInfo();
    stdout.writeln('móvil: ${info.status} ${info.model}');
    expect(info.isReady, isTrue);
    expect(await adb.checkDirectoryExists('$_wa/WhatsApp Images'), isTrue);
    expect(await adb.checkDirectoryExists('$_wa/WhatsApp Video'), isTrue);
    expect(await adb.checkDirectoryExists('$_wa/WhatsApp Inexistente'), isFalse);
    stdout.writeln('SD detectada: ${await adb.detectSDCameraPath()}');
  }, skip: skip);

  test('copia real de una imagen de WhatsApp (ruta con espacios) y no la repite', () async {
    final entries = await adb.listDir('$_wa/WhatsApp Images');
    final e = entries!.firstWhere((x) => x.name == 'IMG-20260122-WA0020.jpg');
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
  }, skip: skip);

  test('copia real de un vídeo lv_0_… (26 MB): tamaño y fecha', () async {
    final entries = await adb.listDir(_camera);
    final e = entries!.firstWhere((x) => x.name == 'lv_0_20260628175344.mp4');
    final o = await SafeCopier(adb).copyFile(
        remotePath: '$_camera/${e.name}',
        remoteSize: e.size,
        remoteModified: e.modified,
        destDir: p.join(dest.path, '2026', '06 - Junio'),
        name: e.name);
    expect(o.kind, CopyKind.copied, reason: '${o.message} ${o.detail}');
    expect(File(o.path!).lengthSync(), e.size);
    stdout.writeln('lv_0: ${o.path} ${e.size} B, fecha ${File(o.path!).lastModifiedSync()}');
  }, skip: skip);

  test('archivo que no existe: falla con mensaje y no deja nada', () async {
    final o = await SafeCopier(adb).copyFile(
        remotePath: '$_camera/NO_EXISTE.jpg',
        remoteSize: 10,
        remoteModified: null,
        destDir: dest.path,
        name: 'NO_EXISTE.jpg');
    expect(o.kind, CopyKind.failed);
    stdout.writeln('mensaje: ${o.message} | detalle: ${o.detail}');
    expect(dest.listSync(), isEmpty);
  }, skip: skip);

  test('cancelar un vídeo de 102 MB a mitad: sin temporal ni archivo final', () async {
    final entries = await adb.listDir(_camera);
    final e = entries!.firstWhere((x) => x.name == 'lv_0_20261009193940.mp4');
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
  }, skip: skip);

  test('pullFile (compatibilidad) con ruta con espacios', () async {
    final out = await adb.pullFile(
        '$_wa/WhatsApp Images/IMG-20260122-WA0020.jpg', p.join(dest.path, 'x.jpg'));
    expect(File(out).existsSync(), isTrue);
  }, skip: skip);
}
