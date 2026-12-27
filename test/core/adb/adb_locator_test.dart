import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_locator.dart';

void main() {
  late Directory tmp;
  final name = AdbLocator.fileName(AdbTool.adb);

  setUp(() => tmp = Directory.systemTemp.createTempSync('locator_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File touch(String rel) {
    final f = File(p.join(tmp.path, rel))..createSync(recursive: true);
    return f;
  }

  test('prefiere tools/adb junto al ejecutable', () async {
    touch('app/tools/adb/$name');
    touch('app/external/adb/${AdbLocator.platformDir}/$name');
    final found = await AdbLocator.find(AdbTool.adb,
        exeDir: p.join(tmp.path, 'app'), cwd: tmp.path, searchPath: false);
    expect(found, p.join(tmp.path, 'app', 'tools', 'adb', name));
  });

  test('sube desde el ejecutable hasta external/adb/<sistema>', () async {
    touch('repo/external/adb/${AdbLocator.platformDir}/$name');
    Directory(p.join(tmp.path, 'repo/build/x64/Release')).createSync(recursive: true);
    final found = await AdbLocator.find(AdbTool.adb,
        exeDir: p.join(tmp.path, 'repo/build/x64/Release'),
        cwd: tmp.path,
        searchPath: false);
    expect(found, endsWith(p.join('external', 'adb', AdbLocator.platformDir, name)));
  });

  test('devuelve null si no está en ningún sitio', () async {
    final found = await AdbLocator.find(AdbTool.scrcpy,
        exeDir: tmp.path, cwd: tmp.path, searchPath: false);
    expect(found, isNull);
  });
}
