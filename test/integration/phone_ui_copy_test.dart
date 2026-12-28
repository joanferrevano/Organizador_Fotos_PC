// Prueba REAL desde la pantalla: se monta la app con el móvil de verdad, se
// marcan casillas y se pulsa Copiar, Cancelar y Seguir copiando como haría una
// persona. Copia una selección pequeña a una carpeta temporal (que borra al
// terminar). Solo LEE del móvil. Se salta sola si no hay móvil autorizado.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_service.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/settings/destination_guard.dart';
import 'package:photo_organizer_pc/core/settings/settings_store.dart';
import 'package:photo_organizer_pc/features/home/presentation/home_view_model.dart';

import '../support/ui_harness.dart';

const _labels = {
  MediaSourceKind.camera: 'Cámara',
  MediaSourceKind.screenshots: 'Capturas de pantalla',
  MediaSourceKind.whatsapp: 'WhatsApp',
};

void main() {
  late Directory tmp;
  late Directory dest;
  late HomeViewModel vm;

  Future<void> wait(WidgetTester tester, bool Function() cond, {int seconds = 120}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!cond() && DateTime.now().isBefore(end)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(cond(), isTrue, reason: 'no se cumplió a tiempo');
  }

  List<File> files() => dest.listSync(recursive: true).whereType<File>().toList();

  Future<bool> start(WidgetTester tester) async {
    if (Platform.environment['SKIP_PHONE_TESTS'] != null) return false;
    final adb = ADBService();
    final ready = await tester.runAsync(() async => (await adb.deviceInfo()).isReady);
    if (ready != true) return false;
    tmp = Directory.systemTemp.createTempSync('phone_ui_');
    dest = Directory(p.join(tmp.path, 'copias'))..createSync();
    addTearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    final settings = File(p.join(tmp.path, 'settings.json'))
      ..writeAsStringSync('{"destination": ${_q(dest.path)}}');
    vm = HomeViewModel(
      adb: adb,
      settings: SettingsStore(file: settings),
      guard: DestinationGuard(exeDir: p.join(tmp.path, 'exe')),
      pollInterval: null,
      launchPhoneScreen: () async {},
    );
    await pumpApp(tester, vm, size: const Size(1100, 800));
    await tester.runAsync(() => vm.init());
    final sw = Stopwatch()..start();
    await wait(tester, () => vm.catalog != null && !vm.reading, seconds: 180);
    stdout.writeln('PANTALLA: lectura del móvil ${sw.elapsedMilliseconds} ms, '
        '${vm.catalog!.files.length} archivos');
    return true;
  }

  /// Un día de [source] con entre [min] y [max] archivos (el más pequeño).
  DateTime? smallDay(MediaSourceKind source, int min, int max) {
    final counts = <DateTime, int>{};
    for (final f in vm.catalog!.plan(CopyRequest(sources: {source})).files) {
      if (!f.date.hasDate) continue;
      final k = DateTime(f.date.date!.year, f.date.date!.month, f.date.date!.day);
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final c = counts.entries.where((e) => e.value >= min && e.value <= max).toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return c.isEmpty ? null : c.first.key;
  }

  /// Un mes de [source] con entre [min] y [max] archivos (el más pequeño).
  (int, int)? month(MediaSourceKind source, int min, int max) {
    final counts = <(int, int), int>{};
    for (final f in vm.catalog!.plan(CopyRequest(sources: {source})).files) {
      if (!f.date.hasDate) continue;
      final k = (f.date.date!.year, f.date.date!.month);
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final c = counts.entries.where((e) => e.value >= min && e.value <= max).toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return c.isEmpty ? null : c.first.key;
  }

  /// Deja marcado solo [label] (pulsando las casillas como una persona).
  Future<void> onlySource(WidgetTester tester, String label, MediaSourceKind kind) async {
    for (final k in vm.selected.toList()) {
      if (k != kind) {
        await tester.tap(find.text(_labels[k]!));
        await tester.pump();
      }
    }
    if (!vm.selected.contains(kind)) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(vm.selected, {kind});
  }

  Future<void> chooseMonth(WidgetTester tester, int y, int m) async {
    await tester.tap(find.text('Un mes'));
    await tester.pump();
    vm.setYear(y);
    vm.setMonth(m);
    await tester.pump();
  }

  testWidgets('copia pequeña completa pulsando Copiar en la pantalla', (tester) async {
    if (!await start(tester)) {
      markTestSkipped('No hay móvil conectado y autorizado.');
      return;
    }
    final day = smallDay(MediaSourceKind.whatsapp, 5, 40);
    expect(day, isNotNull, reason: 'no hay un día pequeño de WhatsApp para la prueba');
    await onlySource(tester, 'WhatsApp', MediaSourceKind.whatsapp);
    await tester.tap(find.text('Un día'));
    await tester.pump();
    vm.setDay(day!);
    await tester.pump();
    final plan = vm.preview!;
    stdout.writeln('PANTALLA: día ${day.year}-${day.month}-${day.day} (WhatsApp): ${plan.files.length} archivos, ${plan.totalBytes} B; botón: ${vm.copyLabel}');
    expect(find.textContaining('Copiar ${plan.files.length}'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, vm.copyLabel));
    await tester.pump();
    await wait(tester, () => vm.isBusy || vm.hasResult);
    await wait(tester, () => vm.hasResult);
    expect(find.text('Copia terminada'), findsOneWidget);
    expect(files().where((f) => f.path.endsWith('.part')), isEmpty);
    expect(files().length, plan.files.length);
    expect(vm.report!.failed, isEmpty);
    stdout.writeln('PANTALLA: copiados ${vm.report!.copied} de ${plan.files.length}; en disco ${files().length}');

    await tester.tap(find.text('Hecho'));
    await tester.pump();
    await wait(tester, () => vm.estimate != null);
    expect(vm.blockReason, 'Todo esto ya está en la carpeta de destino.');
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('cancelar a mitad en la pantalla y seguir copiando', (tester) async {
    if (!await start(tester)) {
      markTestSkipped('No hay móvil conectado y autorizado.');
      return;
    }
    final ym = month(MediaSourceKind.screenshots, 30, 90);
    expect(ym, isNotNull, reason: 'no hay un mes pequeño de capturas para la prueba');
    await onlySource(tester, 'Capturas de pantalla', MediaSourceKind.screenshots);
    await chooseMonth(tester, ym!.$1, ym.$2);
    final total = vm.preview!.files.length;
    await tester.tap(find.widgetWithText(FilledButton, vm.copyLabel));
    await tester.pump();
    await wait(tester, () => vm.isBusy && (vm.progress?.index ?? 0) >= 3);
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await wait(tester, () => vm.hasResult);
    expect(find.text('Copia cancelada'), findsOneWidget);
    expect(files().where((f) => f.path.endsWith('.part')), isEmpty);
    final first = files().length;
    stdout.writeln('PANTALLA: cancelada con $first de $total copiados, quedan ${vm.report!.pending}');
    expect(first, vm.report!.copied);
    expect(first, lessThan(total));

    await tester.tap(find.text('Seguir copiando'));
    await tester.pump();
    await wait(tester, () => vm.hasResult && vm.report!.isComplete, seconds: 300);
    expect(files().length, total);
    expect(files().where((f) => RegExp(r' \(\d+\)\.').hasMatch(p.basename(f.path))), isEmpty,
        reason: 'ningún duplicado (2)');
    expect(vm.report!.skipped, first, reason: 'lo ya copiado se salta');
    stdout.writeln('PANTALLA: al seguir, copiados ${vm.report!.copied}, saltados ${vm.report!.skipped}, total en disco ${files().length}');
  }, timeout: const Timeout(Duration(minutes: 15)));
}

String _q(String s) => '"${s.replaceAll(r'\', r'\\')}"';
