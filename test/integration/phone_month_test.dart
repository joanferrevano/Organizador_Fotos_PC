// Prueba REAL: copia un día pequeño completo a una carpeta temporal y lo
// compara con el listado del móvil; después repite y no debe copiar nada.
// Solo LEE del móvil. Se salta sola si no hay móvil conectado y autorizado.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/adb_service.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/copy/copy_service.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';

void main() {
  test('copia un día pequeño completo y repetirla no copia nada nuevo', () async {
    if (Platform.environment['SKIP_PHONE_TESTS'] != null) {
      markTestSkipped('SKIP_PHONE_TESTS');
      return;
    }
    final adb = ADBService();
    if (!(await adb.deviceInfo()).isReady) {
      markTestSkipped('No hay móvil conectado y autorizado.');
      return;
    }
    final service = CopyService(adb);
    const sources = {
      MediaSourceKind.camera,
      MediaSourceKind.capcut,
      MediaSourceKind.screenshots,
      MediaSourceKind.whatsapp,
    };

    // 1. Listado de todo y elección de un día pequeño (10..120 archivos) con
    //    el mayor número posible de orígenes distintos.
    final all = await service.scan(const CopyRequest(sources: sources));
    final counts = <DateTime, int>{};
    final kinds = <DateTime, Set<MediaSourceKind>>{};
    for (final f in all.files) {
      if (!f.date.hasDate) continue;
      final k = DateTime(f.date.date!.year, f.date.date!.month, f.date.date!.day);
      counts[k] = (counts[k] ?? 0) + 1;
      (kinds[k] ??= {}).add(f.source);
    }
    final candidates = counts.entries.where((e) => e.value >= 10 && e.value <= 120).toList()
      ..sort((a, b) {
        final c = kinds[b.key]!.length.compareTo(kinds[a.key]!.length);
        return c != 0 ? c : a.value.compareTo(b.value);
      });
    if (candidates.isEmpty) {
      markTestSkipped('No hay ningún día con entre 10 y 120 archivos.');
      return;
    }
    final day = candidates.first.key;

    // 2. Escaneo del día (sin copiar): número de archivos y tamaño.
    final plan = await service.scan(CopyRequest(
        sources: sources, dateFilter: DateFilter.day(day.year, day.month, day.day)));
    stdout.writeln('DÍA ${day.year}-${day.month}-${day.day}: ${plan.files.length} archivos, ${plan.totalBytes} bytes '
        '(${plan.countOf(MediaSourceKind.camera)} cámara, ${plan.countOf(MediaSourceKind.capcut)} CapCut, '
        '${plan.countOf(MediaSourceKind.screenshots)} capturas, ${plan.countOf(MediaSourceKind.whatsapp)} WhatsApp)');
    expect(plan.files.length, candidates.first.value);
    expect({...plan.files.map((f) => f.remotePath)}.length, plan.files.length);

    await _copyCompareAndRepeat(service, plan);
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('un día con vídeo de CapCut: se copia completo con el motor y repetir no copia nada', () async {
    if (Platform.environment['SKIP_PHONE_TESTS'] != null) {
      markTestSkipped('SKIP_PHONE_TESTS');
      return;
    }
    final adb = ADBService();
    if (!(await adb.deviceInfo()).isReady) {
      markTestSkipped('No hay móvil conectado y autorizado.');
      return;
    }
    final service = CopyService(adb);
    final all = await service.scan(const CopyRequest(
        sources: {MediaSourceKind.camera, MediaSourceKind.capcut}, volume: VolumeScope.internal));
    final dayBytes = <DateTime, int>{};
    for (final f in all.files) {
      if (!f.date.hasDate) continue;
      final d = DateTime(f.date.date!.year, f.date.date!.month, f.date.date!.day);
      dayBytes[d] = (dayBytes[d] ?? 0) + f.size;
    }
    final days = all.files
        .where((f) => f.source == MediaSourceKind.capcut && f.date.hasDate)
        .map((f) => DateTime(f.date.date!.year, f.date.date!.month, f.date.date!.day))
        .toSet()
        .where((d) => dayBytes[d]! <= 300 * 1024 * 1024)
        .toList()
      ..sort((a, b) => dayBytes[a]!.compareTo(dayBytes[b]!));
    if (days.isEmpty) {
      markTestSkipped('No hay un día con vídeos de CapCut de menos de 300 MB.');
      return;
    }
    final d = days.first;
    final plan = await service.scan(CopyRequest(
        sources: const {MediaSourceKind.camera, MediaSourceKind.capcut},
        volume: VolumeScope.internal,
        dateFilter: DateFilter.day(d.year, d.month, d.day)));
    stdout.writeln('DÍA ${d.year}-${d.month}-${d.day}: ${plan.files.length} archivos, ${plan.totalBytes} bytes '
        '(${plan.countOf(MediaSourceKind.capcut)} CapCut: ${plan.files.where((f) => f.source == MediaSourceKind.capcut).map((f) => f.name).join(', ')})');
    expect(plan.countOf(MediaSourceKind.capcut), greaterThan(0));
    await _copyCompareAndRepeat(service, plan);
  }, timeout: const Timeout(Duration(minutes: 10)));
}

/// Copia [plan] a una carpeta temporal, compara con el listado y repite.
Future<void> _copyCompareAndRepeat(CopyService service, CopyPlan plan) async {
    final dest = Directory.systemTemp.createTempSync('phone_month_');
    addTearDown(() => dest.deleteSync(recursive: true));

    // 3. Copia real.
    final r = await service.run(plan, dest.path);
    stdout.writeln('COPIA: copiados ${r.copied}, saltados ${r.skipped}, fallidos ${r.failed.length}, '
        'bytes ${r.bytesCopied}');
    expect(r.failed, isEmpty, reason: r.failed.map((f) => '${f.name}: ${f.detail}').join('\n'));
    expect(r.copied, plan.files.length);

    List<File> filesNow() => dest.listSync(recursive: true).whereType<File>().toList();
    final copied = filesNow();
    final bytes = copied.fold<int>(0, (a, f) => a + f.lengthSync());
    stdout.writeln('DESTINO: ${copied.length} archivos, $bytes bytes');
    expect(copied.length, plan.files.length);
    expect(bytes, plan.totalBytes);
    expect(copied.any((f) => f.path.endsWith('.part')), isFalse);

    // La fecha original se conserva (±61 s: el listado solo da minutos).
    var badDates = 0;
    for (final f in plan.files) {
      final local = copied.firstWhere((c) => c.path.endsWith(f.name));
      if (f.modified != null &&
          local.lastModifiedSync().difference(f.modified!).abs() > const Duration(seconds: 61)) {
        badDates++;
      }
    }
    stdout.writeln('fechas de modificación que no coinciden: $badDates');
    expect(badDates, 0);

    // 4. Repetir: no debe copiar nada nuevo ni tocar lo ya copiado.
    final before = {for (final f in copied) f.path: f.lastModifiedSync()};
    final again = await service.run(plan, dest.path);
    stdout.writeln('REPETIR: copiados ${again.copied}, saltados ${again.skipped}, fallidos ${again.failed.length}');
    expect(again.copied, 0);
    expect(again.skipped, plan.files.length);
    final after = filesNow();
    expect(after.length, copied.length);
    for (final f in after) {
      expect(f.lastModifiedSync(), before[f.path]);
    }
    final est = await service.estimate(plan, dest.path);
    expect(est.toCopyFiles, 0);
}
