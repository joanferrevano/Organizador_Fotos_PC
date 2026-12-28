import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/copy/copy_service.dart';
import 'package:photo_organizer_pc/core/copy/safe_copier.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';

import '../../support/fake_adb.dart';
import '../../support/fake_phone.dart';

void main() {
  late FakeAdb adb;
  late CopyService service;
  late Directory dest;

  setUp(() {
    adb = FakePhone.standard().adb;
    service = CopyService(adb);
    dest = Directory.systemTemp.createTempSync('copysvc_');
  });
  tearDown(() => dest.deleteSync(recursive: true));

  Future<CopyPlan> scan(Set<MediaSourceKind> s,
          {DateFilter f = const DateFilter.all(), Set<String> other = const {}}) =>
      service.scan(CopyRequest(sources: s, dateFilter: f, otherFolders: other));

  List<String> names(CopyPlan plan) => plan.files.map((f) => f.name).toList()..sort();

  group('escaneo (sin copiar nada)', () {
    test('Cámara: interno + SD; papelera y no multimedia quedan fuera con motivo', () async {
      final plan = await scan({MediaSourceKind.camera});
      expect(plan.files.length, 6);
      expect(plan.leftOut.counts[LeftOutReason.trashed], 1);
      expect(plan.leftOut.counts[LeftOutReason.notMedia], 1);
      expect(plan.leftOut.summary, contains('papelera'));
      expect(plan.totalBytes, 100 + 200 + 300 + 400 + 50 + 120);
      expect(adb.pulled, isEmpty);
    });

    test('Cámara + CapCut: los lv_ se cuentan y se copian UNA sola vez', () async {
      final only = await scan({MediaSourceKind.camera});
      final both = await scan({MediaSourceKind.camera, MediaSourceKind.capcut});
      expect(both.files.length, only.files.length);
      expect(both.totalBytes, only.totalBytes);
      expect(both.duplicatesAvoided, 2);
      expect(both.countOf(MediaSourceKind.capcut), 2);
      expect(both.countOf(MediaSourceKind.camera), 4);
      expect({...both.files.map((f) => f.remotePath)}.length, both.files.length);
    });

    test('solo CapCut: únicamente los lv_ de DCIM/Camera', () async {
      final plan = await scan({MediaSourceKind.capcut});
      expect(names(plan), ['lv_0_20260224153045.mp4', 'lv_1111222233334444555_20260506121500.mp4']);
    });

    test('WhatsApp: solo los archivos directos de Images y Video', () async {
      final plan = await scan({MediaSourceKind.whatsapp});
      expect(names(plan), ['IMG-20260121-WA0001.jpg', 'VID-20260124-WA0004.mp4']);
      expect(plan.files.every((f) => f.folder == 'WhatsApp - Recibidas'), isTrue);
    });

    test('WhatsApp: no entra NADA de Private, Sent ni otras carpetas, ni se leen', () async {
      final phone = FakePhone(adb);
      const wa = FakePhone.wa;
      const fuera = [
        '$wa/WhatsApp Images/Private', '$wa/WhatsApp Images/Sent',
        '$wa/WhatsApp Video/Private', '$wa/WhatsApp Video/Sent',
        '$wa/WhatsApp Animated Gifs', '$wa/WhatsApp Animated Gifs/Private',
        '$wa/WhatsApp Video Notes/202604', '$wa/WhatsApp Documents',
        '${FakePhone.internal}/WhatsApp/Media/WhatsApp Images',
      ];
      for (var i = 0; i < fuera.length; i++) {
        phone.file(fuera[i], 'IMG-20260301-WA90$i.jpg', 20 + i);
      }
      // Todo marcado, incluidas todas las «otras carpetas» que aparezcan.
      final catalog = await service.loadCatalog();
      final plan = catalog.plan(CopyRequest(
          sources: MediaSourceKind.values.toSet(),
          otherFolders: {for (final o in catalog.others) o.path}));
      final wrong = plan.files.where((f) => f.remotePath.toLowerCase().contains('whatsapp') &&
          !CopyService.whatsAppFolders.any((d) => f.remotePath == '$d/${f.name}'));
      expect(wrong, isEmpty);
      expect(plan.files.where((f) => f.name.contains('-WA90')), isEmpty);
      expect(plan.files.any((f) => f.remotePath.contains('/Private/') || f.remotePath.contains('/Sent/')), isFalse);
      expect(catalog.others.any((o) => o.path.toLowerCase().contains('whatsapp')), isFalse);
      expect(catalog.summary(const CopyRequest(sources: {}))[MediaSourceKind.whatsapp]!.files, 2);
      expect(adb.listed.where((d) => d.contains('WhatsApp')).toSet(), CopyService.whatsAppFolders.toSet());
    });

    test('Capturas: se reconocen por la carpeta, también las IMG_…', () async {
      final plan = await scan({MediaSourceKind.screenshots});
      expect(names(plan), ['IMG_20260707_144256.jpg', 'Screenshot_2026-07-08-10-00-00-000_app.jpg']);
    });

    test('los lv_ salen al filtrar por día, mes y año', () async {
      Future<List<String>> lv(DateFilter f) async => names(await scan({MediaSourceKind.capcut}, f: f));
      expect(await lv(const DateFilter.day(2026, 2, 24)), ['lv_0_20260224153045.mp4']);
      expect(await lv(const DateFilter.month(2026, 5)), ['lv_1111222233334444555_20260506121500.mp4']);
      expect((await lv(const DateFilter.year(2026))).length, 2);
      expect(await lv(const DateFilter.day(2026, 2, 25)), isEmpty);
    });

    test('la tarjeta SD se encuentra por /storage, sea cual sea su ID', () async {
      final otro = FakeAdb()..volumes = ['WXYZ-9876'];
      FakePhone(otro).file('/storage/WXYZ-9876/DCIM/Camera', 'IMG_20260301_101010.jpg', 10);
      final plan = await CopyService(otro).scan(const CopyRequest(sources: {MediaSourceKind.camera}));
      expect(names(plan), ['IMG_20260301_101010.jpg']);
      expect(plan.files.single.remotePath, '/storage/WXYZ-9876/DCIM/Camera/IMG_20260301_101010.jpg');
      // Sin tarjeta, solo se mira la memoria interna.
      final sinSd = await CopyService(FakeAdb()..volumes = []).scan(
          const CopyRequest(sources: {MediaSourceKind.camera}, volume: VolumeScope.all));
      expect(sinSd.files, isEmpty);
    });

    test('por día: si el nombre no trae fecha, vale la de modificación', () async {
      const cam = '${FakePhone.internal}/DCIM/Camera';
      FakePhone(adb).file(cam, 'ab12cd34.png', 9, modified: DateTime(2026, 2, 24, 8));
      final plan = await scan({MediaSourceKind.camera}, f: const DateFilter.day(2026, 2, 24));
      expect(names(plan), contains('ab12cd34.png'));
      expect(plan.files.firstWhere((f) => f.name == 'ab12cd34.png').date.source,
          DateSource.modified);
      final otro = await scan({MediaSourceKind.camera}, f: const DateFilter.day(2026, 2, 25));
      expect(names(otro), isNot(contains('ab12cd34.png')));
    });

    test('con filtro de fecha, los "Sin fecha" no se pierden en silencio: se cuentan', () async {
      final plan = await scan({MediaSourceKind.camera}, f: const DateFilter.year(2026));
      expect(plan.files.any((f) => f.name == 'sin_fecha.jpg'), isFalse);
      expect(plan.undatedExcluded, 1);
      final all = await scan({MediaSourceKind.camera});
      expect(all.files.firstWhere((f) => f.name == 'sin_fecha.jpg').date.source, DateSource.none);
    });

    test('solo imágenes / solo vídeos', () async {
      final plan = await service.scan(const CopyRequest(
          sources: {MediaSourceKind.camera}, type: MediaTypeFilter.videos));
      expect(names(plan), ['VID_20260221_030000.mp4', 'lv_0_20260224153045.mp4',
        'lv_1111222233334444555_20260506121500.mp4']);
    });

    test('móvil sin autorizar: error claro, no escanea', () async {
      adb.device = const DeviceInfo(DeviceStatus.unauthorized);
      expect(() => scan({MediaSourceKind.camera}),
          throwsA(isA<DeviceNotReady>().having((e) => e.status, 'status', DeviceStatus.unauthorized)));
    });
  });

  group('Otras carpetas', () {
    test('se detectan en interno y SD con su número de archivos', () async {
      final found = await service.discoverOtherFolders();
      final byLabel = {for (final f in found) '${f.volumeLabel}|${f.label}': f};
      expect(byLabel['Memoria interna|DCIM - Concierto de prueba']!.files, 2);
      expect(byLabel['Memoria interna|Download']!.files, 1, reason: 'el PDF no cuenta');
      expect(byLabel['Tarjeta SD|Pictures - Album']!.files, 1);
      // Ni Cámara, ni Capturas, ni las carpetas de apps.
      expect(found.any((f) => f.path.contains('DCIM/Camera')), isFalse);
      expect(found.any((f) => f.path.contains('Screenshots')), isFalse);
      expect(found.any((f) => f.path.contains('/Android/')), isFalse);
    });

    test('desmarcadas por defecto: sin elegirlas no entra nada', () async {
      final plan = await scan({MediaSourceKind.camera});
      expect(plan.countOf(MediaSourceKind.other), 0);
    });

    test('elegidas: van a "Otras carpetas/<álbum>" y por fecha de modificación', () async {
      final plan = await scan({MediaSourceKind.other},
          other: {'${FakePhone.internal}/DCIM/Concierto de prueba'});
      expect(plan.files.length, 2);
      expect(plan.files.first.folder, 'Otras carpetas/DCIM - Concierto de prueba');
      expect(plan.files.first.date.source, DateSource.modified);
      final r = await service.run(plan, dest.path);
      expect(r.copied, 2);
      expect(File(p.join(dest.path, 'Otras carpetas', 'DCIM - Concierto de prueba',
              '2026', '08 - Agosto', 'IMG_0101.JPG')).existsSync(), isTrue);
    });
  });

  group('copia', () {
    test('estructura, tamaños y repetir no copia nada nuevo', () async {
      final plan = await scan({MediaSourceKind.camera, MediaSourceKind.capcut});
      final est = await service.estimate(plan, dest.path);
      expect(est.toCopyFiles, 6);
      expect(est.toCopyBytes, plan.totalBytes);

      final r = await service.run(plan, dest.path);
      expect(r.copied, 6);
      expect(r.failed, isEmpty);
      expect(r.bytesCopied, plan.totalBytes);
      for (final rel in [
        ['Cámara', '2026', '02 - Febrero', 'IMG_20260221_024644.jpg'],
        ['Cámara', '2026', '02 - Febrero', 'IMG_20260222_100000.jpg'],
        ['CapCut', '2026', '02 - Febrero', 'lv_0_20260224153045.mp4'],
        ['CapCut', '2026', '05 - Mayo', 'lv_1111222233334444555_20260506121500.mp4'],
        ['Cámara', 'Sin fecha', 'sin_fecha.jpg'],
      ]) {
        expect(File(p.joinAll([dest.path, ...rel])).existsSync(), isTrue, reason: rel.join('/'));
      }
      final all = dest.listSync(recursive: true).whereType<File>().toList();
      expect(all.length, 6);
      expect(all.fold<int>(0, (a, f) => a + f.lengthSync()), plan.totalBytes);
      expect(all.any((f) => p.basename(f.path).endsWith('.part')), isFalse);

      final pulledBefore = adb.pulled.length;
      final est2 = await service.estimate(plan, dest.path);
      expect(est2.alreadyThereFiles, 6);
      expect(est2.toCopyFiles, 0);
      final again = await service.run(plan, dest.path);
      expect(again.copied, 0);
      expect(again.skipped, 6);
      expect(adb.pulled.length, pulledBefore, reason: 'no descarga nada otra vez');
    });

    test('un fallo en un archivo no para los demás', () async {
      final plan = await scan({MediaSourceKind.camera});
      adb.contents.remove('${FakePhone.internal}/DCIM/Camera/VID_20260221_030000.mp4');
      final r = await service.run(plan, dest.path);
      expect(r.copied, 5);
      expect(r.failed.length, 1);
      expect(r.failed.single.name, 'VID_20260221_030000.mp4');
      expect(r.failed.single.message, contains('ya no está'));
      expect(r.deviceLost, isFalse);
    });

    test('móvil desconectado a mitad: para, avisa y al repetir sigue por donde iba', () async {
      final plan = await scan({MediaSourceKind.camera});
      var n = 0;
      adb.onPullStart = (_) async {
        if (++n == 3) {
          adb.device = const DeviceInfo(DeviceStatus.noDevice);
          adb.forcedResult = const PullResult(
              ok: false, error: 'adb: error: no devices/emulators found');
        }
      };
      final r = await service.run(plan, dest.path);
      expect(r.deviceLost, isTrue);
      expect(r.copied, 2);
      expect(r.pending, 4);
      expect(r.failed, isEmpty, reason: 'no es un fallo del archivo');
      final files = dest.listSync(recursive: true).whereType<File>().toList();
      expect(files.length, 2);
      expect(files.any((f) => p.basename(f.path).startsWith('.')), isFalse, reason: 'sin temporales');

      // Se vuelve a conectar y se repite.
      adb.device = const DeviceInfo(DeviceStatus.ready, serial: 'FAKE');
      adb.forcedResult = null;
      adb.onPullStart = null;
      adb.pulled.clear();
      final again = await service.run(await scan({MediaSourceKind.camera}), dest.path);
      expect(again.skipped, 2);
      expect(again.copied, 4);
      expect(again.deviceLost, isFalse);
      expect(adb.pulled.length, 4, reason: 'solo descarga lo que faltaba');
    });

    test('desconexión detectada aunque adb no diga "no devices"', () async {
      final plan = await scan({MediaSourceKind.camera});
      adb.onPullStart = (_) async {
        adb.device = const DeviceInfo(DeviceStatus.offline);
        adb.forcedResult = const PullResult(ok: false, error: 'algo raro');
      };
      final r = await service.run(plan, dest.path);
      expect(r.deviceLost, isTrue);
      expect(r.failed, isEmpty);
    });

    test('cancelar: para, lo copiado se queda y queda el resto pendiente', () async {
      final plan = await scan({MediaSourceKind.camera});
      final token = CancelToken();
      var n = 0;
      adb.onPullStart = (_) async {
        if (++n == 3) token.cancel();
      };
      final r = await service.run(plan, dest.path, cancel: token);
      expect(r.cancelled, isTrue);
      expect(r.copied, 2);
      expect(r.pending, 4);
      expect(dest.listSync(recursive: true).whereType<File>().length, 2);
    });

    test('el progreso avanza y llega al total de bytes', () async {
      final plan = await scan({MediaSourceKind.camera});
      final events = <CopyProgress>[];
      await service.run(plan, dest.path, onProgress: events.add);
      expect(events.first.index, 1);
      expect(events.last.index, plan.files.length);
      expect(events.last.total, plan.files.length);
      for (var i = 1; i < events.length; i++) {
        expect(events[i].bytesDone, greaterThanOrEqualTo(events[i - 1].bytesDone));
      }
    });
  });

  group('problemas del PC: se para todo con un motivo claro', () {
    test('disco lleno (lo dice el error): para y deja el resto pendiente', () async {
      final plan = await scan({MediaSourceKind.camera});
      var n = 0;
      adb.onPullStart = (_) async {
        if (++n == 3) {
          adb.forcedResult = const PullResult(
              ok: false, error: 'adb: error: failed to copy: No space left on device');
        }
      };
      final r = await service.run(plan, dest.path);
      expect(r.stopReason, StopReason.diskFull);
      expect(r.copied, 2);
      expect(r.pending, 4);
      expect(r.failed, isEmpty, reason: 'no es un fallo del archivo');
      expect(adb.pulled.length, 3, reason: 'no insiste con los demás');
      expect(dest.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.part')), isEmpty);
    });

    test('disco lleno (se detecta por el espacio libre)', () async {
      final svc = CopyService(adb, copier: SafeCopier(adb, freeSpace: (_) async => 10));
      final plan = await scan({MediaSourceKind.camera});
      adb.forcedResult = const PullResult(ok: false, error: 'adb: error: failed to copy');
      final r = await svc.run(plan, dest.path);
      expect(r.stopReason, StopReason.diskFull);
    });

    test('la carpeta de destino desaparece a mitad (disco desconectado)', () async {
      final plan = await scan({MediaSourceKind.camera});
      final target = Directory(p.join(dest.path, 'subcarpeta'))..createSync();
      var n = 0;
      adb.onPullStart = (_) async {
        if (++n == 3) target.deleteSync(recursive: true);
      };
      final r = await service.run(plan, target.path);
      expect(r.stopReason, StopReason.destinationMissing);
      expect(r.pending, greaterThan(0));
      expect(r.failed, isEmpty);
    });

    test('sin permiso para escribir', () async {
      final plan = await scan({MediaSourceKind.camera});
      adb.forcedResult = const PullResult(ok: false, error: 'adb: error: failed to copy');
      final svc = CopyService(adb,
          copier: SafeCopier(adb, writeProbe: (_) async {
            throw const FileSystemException('denegado', '', OSError('Acceso denegado', 5));
          }));
      final r = await svc.run(plan, dest.path);
      expect(r.stopReason, StopReason.noPermission);
    });

    test('un fallo normal de un archivo NO para la copia', () async {
      final plan = await scan({MediaSourceKind.camera});
      adb.contents.remove('${FakePhone.internal}/DCIM/Camera/VID_20260221_030000.mp4');
      final r = await service.run(plan, dest.path);
      expect(r.stopReason, isNull);
      expect(r.copied, 5);
    });

    test('los bytes de archivos saltados se avisan para el tiempo restante', () async {
      final plan = await scan({MediaSourceKind.camera});
      await service.run(plan, dest.path);
      final events = <CopyProgress>[];
      await service.run(plan, dest.path, onProgress: events.add);
      expect(events.last.skippedBytes, greaterThan(0));
    });
  });
}

