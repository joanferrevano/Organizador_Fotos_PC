import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/copy_controller.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/settings/destination_guard.dart';
import 'package:photo_organizer_pc/core/settings/settings_store.dart';

import '../../support/fake_adb.dart';
import '../../support/fake_phone.dart';

void main() {
  late Directory tmp;
  late FakeAdb adb;
  late File settingsFile;
  late String picked;
  var pickerCalls = 0;
  int? freeBytes;

  CopyController make() => CopyController(
        adb: adb,
        settings: SettingsStore(file: settingsFile),
        guard: DestinationGuard(exeDir: p.join(tmp.path, 'app_exe')),
        pickFolder: ({String? initialDirectory}) async {
          pickerCalls++;
          return picked;
        },
        freeSpace: (_) async => freeBytes,
      );

  const camera = CopyRequest(sources: {MediaSourceKind.camera});

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ctrl_');
    adb = FakePhone.standard().adb;
    settingsFile = File(p.join(tmp.path, 'cfg', 'settings.json'));
    picked = p.join(tmp.path, 'destino');
    pickerCalls = 0;
    freeBytes = null;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('sin móvil: instrucciones sencillas y no copia', () async {
    adb.device = const DeviceInfo(DeviceStatus.noDevice);
    final c = make();
    await c.start(camera);
    expect(c.errorMessage, contains('Conéctalo por USB'));
    expect(adb.pulled, isEmpty);
    expect(c.isBusy, isFalse);
  });

  test('sin autorizar: dice qué pulsar en el móvil', () async {
    adb.device = const DeviceInfo(DeviceStatus.unauthorized);
    final c = make();
    await c.start(camera);
    expect(c.errorMessage, contains('Permitir depuración USB'));
    expect(adb.pulled, isEmpty);
  });

  test('la primera vez pide la carpeta, la recuerda y no la vuelve a pedir', () async {
    final c = make();
    await c.init();
    expect(c.destination, isNull);
    await c.start(camera);
    expect(pickerCalls, 1);
    expect(c.report!.copied, 6);
    expect(c.successMessage, 'Copiados 6, saltados 0.');
    expect(Directory(p.join(picked, 'Cámara')).existsSync(), isTrue);

    final c2 = make(); // otra sesión de la app
    await c2.init();
    expect(c2.destination, picked);
    await c2.start(camera);
    expect(pickerCalls, 1, reason: 'recordada');
    expect(c2.report!.copied, 0);
    expect(c2.report!.skipped, 6);
  });

  test('rechaza un destino dentro de un proyecto y no copia', () async {
    final project = p.join(tmp.path, 'proyecto');
    File(p.join(project, 'pubspec.yaml')).createSync(recursive: true);
    picked = p.join(project, 'fotos');
    final c = make();
    await c.start(camera);
    expect(c.errorMessage, contains('dentro de un proyecto'));
    expect(c.destination, isNull);
    expect(adb.pulled, isEmpty);
    expect(Directory(picked).existsSync(), isFalse, reason: 'ni se crea');
  });

  test('si se cancela el selector no pasa nada raro', () async {
    final c = CopyController(
      adb: adb,
      settings: SettingsStore(file: settingsFile),
      guard: DestinationGuard(exeDir: p.join(tmp.path, 'x')),
      pickFolder: ({String? initialDirectory}) async => null,
      freeSpace: (_) async => null,
    );
    await c.start(camera);
    expect(c.errorMessage, contains('Elige una carpeta'));
    expect(adb.pulled, isEmpty);
  });

  test('un destino guardado que ya no es válido se vuelve a pedir', () async {
    await SettingsStore(file: settingsFile).saveDestination(p.join(tmp.path, 'exe_zone', 'x'));
    final c = CopyController(
      adb: adb,
      settings: SettingsStore(file: settingsFile),
      guard: DestinationGuard(exeDir: p.join(tmp.path, 'exe_zone')),
      pickFolder: ({String? initialDirectory}) async => picked,
      freeSpace: (_) async => null,
    );
    await c.init();
    await c.start(camera);
    expect(c.destination, picked);
  });

  test('sin espacio en el disco: avisa antes de copiar y no copia nada', () async {
    freeBytes = 1000; // hay menos que los 100 MB de margen
    final c = make();
    await c.start(camera);
    expect(c.errorMessage, contains('No hay espacio suficiente'));
    expect(adb.pulled, isEmpty);
  });

  test('móvil desconectado a mitad: mensaje claro con qué hacer', () async {
    final c = make();
    var n = 0;
    adb.onPullStart = (_) async {
      if (++n == 3) {
        adb.device = const DeviceInfo(DeviceStatus.noDevice);
        adb.forcedResult = const PullResult(ok: false, error: 'no devices/emulators found');
      }
    };
    await c.start(camera);
    expect(c.report!.deviceLost, isTrue);
    expect(c.errorMessage, contains('Se ha perdido la conexión'));
    expect(c.errorMessage, contains('seguirá por donde iba'));
    expect(c.errorMessage, contains('Faltan 4'));
  });

  test('cancelar desde el controlador', () async {
    final c = make();
    var n = 0;
    adb.onPullStart = (_) async {
      if (++n == 2) c.cancel();
    };
    await c.start(camera);
    expect(c.report!.cancelled, isTrue);
    expect(c.successMessage, contains('Copia cancelada'));
    expect(c.isBusy, isFalse);
  });

  test('errores con detalle técnico aparte', () async {
    final c = make();
    adb.contents.remove('${FakePhone.internal}/DCIM/Camera/VID_20260221_030000.mp4');
    await c.start(camera);
    expect(c.errorMessage, contains('fallidos 1'));
    expect(c.errorDetail, contains('VID_20260221_030000.mp4'));
  });

  test('hay un resumen de lo dejado fuera para mostrar', () async {
    final c = make();
    final plan = await c.scan(camera);
    expect(plan!.leftOut.summary, contains('1 de la papelera'));
    expect(plan.files.length, 6);
    expect(CopyController.formatBytes(plan.totalBytes), '1.1 KB');
  });
}
