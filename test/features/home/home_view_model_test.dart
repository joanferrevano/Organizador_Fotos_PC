import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/copy/format.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';
import 'package:photo_organizer_pc/features/home/presentation/home_view_model.dart';

import '../../support/fake_adb.dart';
import '../../support/fake_phone.dart';
import '../../support/ui_harness.dart';

Future<void> idle(HomeViewModel vm) async {
  for (var i = 0; i < 500; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (i >= 2 && !vm.reading) return;
  }
  fail('el ViewModel no terminó de mirar el móvil');
}

void main() {
  const dest = r'D:\Copias de ejemplo';
  late Harness h;
  late FakeAdb adb;

  setUp(() {
    adb = FakePhone.showcase().adb;
    h = makeVm(adb, destination: dest);
  });
  tearDown(() {
    h.vm.dispose();
    h.tmp.deleteSync(recursive: true);
  });

  Future<HomeViewModel> started() async {
    await h.vm.init();
    await idle(h.vm);
    return h.vm;
  }

  group('qué se ofrece y con qué valores', () {
    test('al abrir: solo Cámara marcada; Enviadas y Otras carpetas desmarcadas', () async {
      final vm = await started();
      expect(vm.selected, {MediaSourceKind.camera});
      expect(vm.otherSelected, isEmpty);
      expect(vm.others.length, 3, reason: 'se detectan y se muestran con sus recuentos');
      expect(vm.others.map((o) => o.files).toSet(), {35, 25, 50});
      expect(vm.preview!.countOf(MediaSourceKind.whatsappSent), 0);
      expect(vm.preview!.countOf(MediaSourceKind.other), 0);
    });

    test('marcar «WhatsApp enviados» añade esos archivos', () async {
      final vm = await started();
      final before = vm.preview!.files.length;
      vm.toggleSource(MediaSourceKind.whatsappSent, true);
      expect(vm.preview!.countOf(MediaSourceKind.whatsappSent), 120);
      expect(vm.preview!.files.length, before + 120);
    });

    test('marcar una carpeta de «Otras carpetas» la añade al plan', () async {
      final vm = await started();
      final concierto = vm.others.firstWhere((o) => o.label.contains('Concierto'));
      vm.toggleOther(concierto.path, true);
      await idle(vm);
      expect(vm.request.sources, contains(MediaSourceKind.other));
      expect(vm.preview!.countOf(MediaSourceKind.other), 50);
      vm.toggleOther(concierto.path, false);
      await idle(vm);
      expect(vm.preview!.countOf(MediaSourceKind.other), 0);
    });

    test('Cámara + CapCut: los mismos archivos una sola vez', () async {
      final vm = await started();
      final cam = vm.preview!.files.length;
      vm.toggleSource(MediaSourceKind.capcut, true);
      await idle(vm);
      expect(vm.preview!.files.length, cam);
      expect(vm.preview!.countOf(MediaSourceKind.capcut), 6);
    });

    test('fechas: Hoy, mes, día', () async {
      final vm = await started();
      vm.setDateMode(DateMode.today); // reloj: 28-03-2026
      await idle(vm);
      expect(vm.dateFilter.toString(), '2026-03-28');
      expect(vm.preview!.files, isNotEmpty);
      vm.setDateMode(DateMode.day);
      vm.setDay(DateTime(2026, 4, 15));
      await idle(vm);
      expect(vm.preview!.files, isEmpty);
      vm.setDateMode(DateMode.month);
      vm.setYear(2026);
      vm.setMonth(3);
      await idle(vm);
      final march = vm.preview!.files.length;
      expect(march, 141, reason: 'los datos de ejemplo reparten la cámara entre enero, febrero y marzo');
      vm.setMonth(1);
      await idle(vm);
      final jan = vm.preview!.files.length;
      vm.setMonth(2);
      await idle(vm);
      expect(jan + vm.preview!.files.length + march, 425);
      vm.setMonth(3);
      vm.setDateMode(DateMode.day);
      vm.setDay(DateTime(2026, 3, 12));
      await idle(vm);
      expect(vm.preview!.files, isNotEmpty);
      expect(vm.preview!.files.length, lessThan(march));
    });

    test('más opciones: solo fotos y solo tarjeta SD', () async {
      final vm = await started();
      vm.setType(MediaTypeFilter.images);
      await idle(vm);
      expect(vm.preview!.files.every((f) => MediaTypes.isImage(f.name)), isTrue);
      vm.setVolume(VolumeScope.internal);
      await idle(vm);
      expect(vm.preview!.files, isEmpty, reason: 'la cámara interna solo tiene vídeos de CapCut');
    });

    test('cambios seguidos: manda el último, no uno antiguo', () async {
      final vm = await started();
      vm.toggleSource(MediaSourceKind.screenshots, true);
      vm.toggleSource(MediaSourceKind.whatsappReceived, true);
      vm.toggleSource(MediaSourceKind.screenshots, false);
      await idle(vm);
      expect(vm.preview!.countOf(MediaSourceKind.screenshots), 0);
      expect(vm.preview!.countOf(MediaSourceKind.whatsappReceived), 450);
    });
  });

  group('el botón Copiar', () {
    test('dice lo que va a hacer', () async {
      final vm = await started();
      expect(vm.canCopy, isTrue);
      expect(vm.blockReason, isNull);
      expect(vm.copyLabel,
          'Copiar ${filesText(425)} · ${formatBytes(vm.preview!.totalBytes)}');
      expect(vm.copyLabel, startsWith('Copiar 425 archivos · 8,5 GB'));
    });

    test('sin móvil: lo explica', () async {
      adb.device = const DeviceInfo(DeviceStatus.noDevice);
      final vm = await started();
      expect(vm.canCopy, isFalse);
      expect(vm.blockReason, 'Conecta el móvil para poder copiar.');
      expect(vm.preview, isNull);
    });

    test('sin autorizar: lo explica', () async {
      adb.device = const DeviceInfo(DeviceStatus.unauthorized);
      final vm = await started();
      expect(vm.blockReason, contains('Permite la conexión en el móvil'));
    });

    test('nada marcado', () async {
      final vm = await started();
      vm.toggleSource(MediaSourceKind.camera, false);
      expect(vm.blockReason, 'Marca qué quieres copiar.');
      expect(vm.preview, isNull);
    });

    test('leyendo el móvil por primera vez', () async {
      final gate = Completer<void>();
      adb.listGate = gate.future;
      await h.vm.init();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(h.vm.reading, isTrue);
      expect(h.vm.blockReason, contains('Leyendo el móvil'));
      gate.complete();
      await idle(h.vm);
      expect(h.vm.blockReason, isNull);
    });

    test('sin resultados con esa selección', () async {
      final vm = await started();
      vm.setDateMode(DateMode.day);
      vm.setDay(DateTime(2026, 4, 15));
      await idle(vm);
      expect(vm.blockReason, contains('No hay archivos con esta selección'));
    });

    test('sin carpeta de destino', () async {
      final h2 = makeVm(adb);
      addTearDown(() => h2.tmp.deleteSync(recursive: true));
      await h2.vm.init();
      await idle(h2.vm);
      expect(h2.vm.blockReason, 'Elige dónde guardar las copias.');
      expect(h2.vm.copyLabel, startsWith('Copiar 425 archivos'));
      h2.vm.dispose();
    });

    test('sin espacio en el disco', () async {
      final h2 = makeVm(adb, destination: dest, freeBytes: 1024 * 1024 * 1024);
      addTearDown(() => h2.tmp.deleteSync(recursive: true));
      await h2.vm.init();
      await idle(h2.vm);
      expect(h2.vm.blockReason, contains('No hay espacio suficiente'));
      expect(h2.vm.blockReason, contains('faltan unos 7,'));
      h2.vm.dispose();
    });

    test('si se pierde el móvil, se vacía la vista previa', () async {
      final vm = await started();
      adb.device = const DeviceInfo(DeviceStatus.noDevice);
      await vm.refresh();
      expect(vm.preview, isNull);
      expect(vm.canCopy, isFalse);
      expect(vm.others, isEmpty);
    });
  });

  group('copiar de verdad (móvil simulado)', () {
    test('copia, y después dice que todo ya está copiado', () async {
      final real = FakePhone.standard().adb;
      final out = Directory.systemTemp.createTempSync('home_copy_');
      addTearDown(() => out.deleteSync(recursive: true));
      final h2 = makeVm(real, destination: out.path);
      addTearDown(() => h2.tmp.deleteSync(recursive: true));
      await h2.vm.init();
      await idle(h2.vm);
      expect(h2.vm.copyLabel, startsWith('Copiar 6 archivos'));
      await h2.vm.copyNow();
      expect(h2.vm.report!.copied, 6);
      expect(h2.vm.report!.skipped, 0);
      expect(h2.vm.hasResult, isTrue);
      for (var i = 0; i < 200 && h2.vm.estimate == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(h2.vm.blockReason, 'Todo esto ya está en la carpeta de destino.');
      expect(h2.vm.canCopy, isFalse);
      h2.vm.dispose();
    });
  });
}

