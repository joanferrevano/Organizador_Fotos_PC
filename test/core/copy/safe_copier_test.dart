import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/safe_copier.dart';

import '../../support/fake_adb.dart';

const _dir = '/storage/emulated/0/DCIM/Camera';
final _when = DateTime(2026, 2, 21, 2, 46);

void main() {
  late Directory dest;
  late FakeAdb adb;
  late SafeCopier copier;

  setUp(() {
    dest = Directory.systemTemp.createTempSync('safecopy_');
    adb = FakeAdb()..addFile(_dir, 'VID_1.mp4', List.filled(1000, 7), modified: _when);
    copier = SafeCopier(adb);
  });
  tearDown(() => dest.deleteSync(recursive: true));

  Future<CopyOutcome> copy({CancelToken? cancel, String name = 'VID_1.mp4'}) =>
      copier.copyFile(
          remotePath: '$_dir/VID_1.mp4',
          remoteSize: adb.contents['$_dir/VID_1.mp4']!.length,
          remoteModified: _when,
          destDir: dest.path,
          name: name,
          cancel: cancel);

  List<String> names() =>
      dest.listSync().map((e) => p.basename(e.path)).toList()..sort();

  test('copia bien: nombre final, tamaño correcto, fecha original y sin temporales', () async {
    final o = await copy();
    expect(o.kind, CopyKind.copied);
    expect(names(), ['VID_1.mp4']);
    final f = File(p.join(dest.path, 'VID_1.mp4'));
    expect(f.lengthSync(), 1000);
    expect(f.lastModifiedSync().difference(_when).abs().inSeconds, lessThan(2));
  });

  test('un archivo idéntico que ya existe se salta', () async {
    await copy();
    final o = await copy();
    expect(o.kind, CopyKind.skipped);
    expect(names(), ['VID_1.mp4']);
    expect(adb.pulled.length, 1, reason: 'no vuelve a descargarlo');
  });

  test('mismo nombre pero distinto contenido: guarda los dos y no pisa el original', () async {
    File(p.join(dest.path, 'VID_1.mp4')).writeAsBytesSync([1, 2, 3]);
    final o = await copy();
    expect(o.kind, CopyKind.copied);
    expect(names(), ['VID_1 (2).mp4', 'VID_1.mp4']);
    expect(File(p.join(dest.path, 'VID_1.mp4')).readAsBytesSync(), [1, 2, 3]);
    // Repetirlo no crea un tercero.
    expect((await copy()).kind, CopyKind.skipped);
    expect(names(), ['VID_1 (2).mp4', 'VID_1.mp4']);
  });

  test('si adb falla: no queda nada y no se toca lo que había', () async {
    File(p.join(dest.path, 'otra.jpg')).writeAsBytesSync([9]);
    adb.forcedResult = const PullResult(ok: false, error: 'adb: error: no devices/emulators found');
    final o = await copy();
    expect(o.kind, CopyKind.failed);
    expect(o.deviceGone, isTrue);
    expect(o.message, contains('desconectado'));
    expect(o.detail, contains('no devices'));
    expect(names(), ['otra.jpg']);
  });

  test('copia a medias (tamaño distinto): se descarta y no hay archivo final', () async {
    adb.truncate = true;
    final o = await copy();
    expect(o.kind, CopyKind.failed);
    expect(o.message, contains('incompleta'));
    expect(names(), isEmpty);
  });

  test('cancelar a mitad borra solo su temporal', () async {
    File(p.join(dest.path, 'otra.jpg')).writeAsBytesSync([9]);
    final token = CancelToken();
    adb.onPullStart = (_) async => token.cancel();
    final o = await copy(cancel: token);
    expect(o.kind, CopyKind.cancelled);
    expect(names(), ['otra.jpg']);
  });

  test('disco lleno: mensaje claro', () async {
    adb.forcedResult = const PullResult(ok: false, error: 'No space left on device');
    final o = await copy();
    expect(o.message, contains('espacio'));
    expect(names(), isEmpty);
  });

  test('nunca borra temporales ajenos', () async {
    final ajeno = File(p.join(dest.path, '.otro.123.part'))..writeAsBytesSync([1]);
    adb.truncate = true;
    await copy();
    expect(ajeno.existsSync(), isTrue);
  });

  test('crea la carpeta de destino si no existe', () async {
    final o = await copier.copyFile(
        remotePath: '$_dir/VID_1.mp4',
        remoteSize: 1000,
        remoteModified: _when,
        destDir: p.join(dest.path, '2026', '02 - Febrero'),
        name: 'VID_1.mp4');
    expect(o.kind, CopyKind.copied);
    expect(File(p.join(dest.path, '2026', '02 - Febrero', 'VID_1.mp4')).existsSync(), isTrue);
  });

  test('foto.jpg distinta + foto (2).jpg idéntica: repetir salta, no crea (3)', () async {
    adb.addFile(_dir, 'foto.jpg', List.filled(500, 3), modified: _when);
    Future<CopyOutcome> go() => copier.copyFile(
        remotePath: '$_dir/foto.jpg',
        remoteSize: 500,
        remoteModified: _when,
        destDir: dest.path,
        name: 'foto.jpg');
    // En el PC: "foto.jpg" es OTRA foto y "foto (2).jpg" es la del móvil.
    File(p.join(dest.path, 'foto.jpg')).writeAsBytesSync([1, 2, 3]);
    final igual = File(p.join(dest.path, 'foto (2).jpg'))
      ..writeAsBytesSync(List.filled(500, 3));
    igual.setLastModifiedSync(_when);

    final o = await go();
    expect(o.kind, CopyKind.skipped);
    expect(o.path, igual.path);
    expect(names(), ['foto (2).jpg', 'foto.jpg']);
    expect(adb.pulled, isEmpty, reason: 'ni siquiera la descarga');
  });
}
