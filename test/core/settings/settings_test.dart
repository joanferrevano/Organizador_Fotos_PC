import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/settings/destination_guard.dart';
import 'package:photo_organizer_pc/core/settings/settings_store.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('settings_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('el destino se guarda y se recuerda', () async {
    final file = File(p.join(tmp.path, 'cfg', 'settings.json'));
    expect(await SettingsStore(file: file).loadDestination(), isNull);
    await SettingsStore(file: file).saveDestination(r'D:\Fotos');
    expect(await SettingsStore(file: file).loadDestination(), r'D:\Fotos');
  });

  test('un archivo de ajustes corrupto no rompe nada', () async {
    final file = File(p.join(tmp.path, 's.json'))..writeAsStringSync('{{{ no es json');
    expect(await SettingsStore(file: file).loadDestination(), isNull);
    await SettingsStore(file: file).saveDestination('X');
    expect(await SettingsStore(file: file).loadDestination(), 'X');
  });

  group('DestinationGuard', () {
    final guard = DestinationGuard(exeDir: p.join(Directory.systemTemp.path, 'app_exe_fake'));

    test('acepta una carpeta normal (y la crea)', () async {
      final d = p.join(tmp.path, 'Mis fotos');
      expect(await guard.validate(d), isNull);
      expect(Directory(d).existsSync(), isTrue);
      expect(Directory(d).listSync(), isEmpty, reason: 'no deja el archivo de prueba');
    });

    test('rechaza una carpeta dentro de un proyecto Flutter (pubspec.yaml)', () async {
      File(p.join(tmp.path, 'proyecto', 'pubspec.yaml')).createSync(recursive: true);
      expect(await guard.validate(p.join(tmp.path, 'proyecto', 'fotos')), contains('proyecto'));
      expect(await guard.validate(p.join(tmp.path, 'proyecto')), contains('proyecto'));
    });

    test('rechaza una carpeta dentro de un repositorio git', () async {
      Directory(p.join(tmp.path, 'repo', '.git')).createSync(recursive: true);
      expect(await guard.validate(p.join(tmp.path, 'repo', 'a', 'b')), isNotNull);
    });

    test('rechaza la carpeta del propio ejecutable', () async {
      final exe = p.join(tmp.path, 'app');
      Directory(exe).createSync();
      final g = DestinationGuard(exeDir: exe);
      expect(await g.validate(p.join(exe, 'fotos')), contains('dentro de la propia app'));
    });

    test('vacío o sin elegir', () async {
      expect(await guard.validate(null), isNotNull);
      expect(await guard.validate('  '), isNotNull);
    });
  });
}
