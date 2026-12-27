import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';

import '../../support/fake_adb.dart';
import '../../support/fake_phone.dart';
import '../../support/ui_harness.dart';

const _dest = r'D:\Copias de ejemplo';

void main() {
  setUpAll(() async => loadRealFont());

  testWidgets('listo: el botón dice qué copia y cambia al marcar «enviados»', (tester) async {
    final h = makeVm(FakePhone.showcase().adb, destination: _dest);
    await pumpApp(tester, h.vm, size: const Size(1100, 1150));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    expect(find.text('Móvil conectado'), findsOneWidget);
    expect(find.text('Copiar 425 archivos · 8,5 GB'), findsOneWidget);

    await tester.tap(find.text('WhatsApp · enviados'));
    await settle(tester, vm: h.vm);
    expect(find.text('Copiar 545 archivos · 8,5 GB'), findsOneWidget);
    expect(find.text('120 archivos · 17,2 MB'), findsOneWidget);
  });

  testWidgets('sin móvil: se explica y nada se puede tocar', (tester) async {
    final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.noDevice);
    final h = makeVm(adb, destination: _dest);
    await pumpApp(tester, h.vm, size: const Size(1100, 1150));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    expect(find.text('No se encuentra el móvil'), findsOneWidget);
    expect(find.text('Conecta el móvil para poder copiar.'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Capturas de pantalla'), warnIfMissed: false);
    await tester.pump();
    expect(h.vm.selected, {MediaSourceKind.camera}, reason: 'bloqueado');
  });

  testWidgets('sin destino: el motivo está a la vista y el botón desactivado', (tester) async {
    final h = makeVm(FakePhone.showcase().adb);
    await pumpApp(tester, h.vm, size: const Size(1100, 1150));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    expect(find.text('Elige dónde guardar las copias.'), findsOneWidget);
    expect(find.text('Elegir carpeta'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  testWidgets('elegir carpeta con el selector la recuerda y activa Copiar', (tester) async {
    final out = _TempDir.make();
    addTearDown(out.cleanup);
    final h = makeVm(FakePhone.showcase().adb, picker: ({String? initialDirectory}) async => out.path);
    await pumpApp(tester, h.vm, size: const Size(1100, 1150));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    await tester.tap(find.text('Elegir carpeta'));
    await settle(tester, vm: h.vm, until: () => h.vm.estimate != null);
    expect(h.vm.destination, out.path);
    expect(h.vm.blockReason, isNull);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    expect(find.text('Cambiar'), findsOneWidget);
  });

  testWidgets('con el teclado: Tab llega a las casillas y Espacio las marca', (tester) async {
    final h = makeVm(FakePhone.showcase().adb, destination: _dest);
    await pumpApp(tester, h.vm, size: const Size(1100, 1150));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);

    // Orden: «Ver la pantalla del móvil», Cámara, Capturas…
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester, vm: h.vm);
    expect(h.vm.selected, contains(MediaSourceKind.screenshots));
  });

  testWidgets('con el teclado se puede copiar: Tab hasta Copiar y Enter', (tester) async {
    final phone = FakePhone.standard();
    final out = _TempDir.make();
    addTearDown(out.cleanup);
    final h = makeVm(phone.adb, destination: out.path);
    await pumpApp(tester, h.vm, size: const Size(1100, 1150));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    // Se llega al botón solo con Tab.
    var onButton = false;
    for (var i = 0; i < 40 && !onButton; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      onButton = FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<FilledButton>() !=
          null;
    }
    expect(onButton, isTrue, reason: 'Tab no llega al botón Copiar');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester, vm: h.vm, until: () => h.vm.report != null);
    expect(h.vm.report?.copied, 6);
  });

  testWidgets('Más opciones y Otras carpetas están plegadas y se despliegan', (tester) async {
    final h = makeVm(FakePhone.showcase().adb, destination: _dest);
    await pumpApp(tester, h.vm, size: const Size(1100, 1500));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    expect(find.text('Memoria interna y tarjeta SD'), findsNothing);
    expect(find.textContaining('Concierto de ejemplo'), findsNothing);
    expect(find.textContaining('No se copian si no las marcas'), findsOneWidget);
    await tester.tap(find.text('Más opciones'));
    await tester.tap(find.text('Otras carpetas'));
    await tester.pump();
    expect(find.text('Memoria interna y tarjeta SD'), findsOneWidget);
    expect(find.textContaining('Concierto de ejemplo'), findsOneWidget);
    expect(find.text('50 archivos · 650 MB'), findsOneWidget);
  });

  testWidgets('lo dejado fuera: una línea y el detalle desplegable', (tester) async {
    final h = makeVm(FakePhone.showcase().adb, destination: _dest);
    await pumpApp(tester, h.vm, size: const Size(1100, 1150));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    expect(find.textContaining('Se dejan fuera 23 archivos'), findsOneWidget);
    expect(find.text('· 23 en la papelera de la galería'), findsNothing);
    await tester.tap(find.text('Ver detalle'));
    await tester.pump();
    expect(find.text('· 23 en la papelera de la galería'), findsOneWidget);
  });

  testWidgets('textos sin jerga: no aparece adb, pull ni lv_', (tester) async {
    final h = makeVm(FakePhone.showcase().adb, destination: _dest);
    await pumpApp(tester, h.vm, size: const Size(1100, 1700));
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    await tester.tap(find.text('Más opciones'));
    await tester.tap(find.text('Otras carpetas'));
    await tester.tap(find.text('Ver detalle'));
    await tester.pump();
    final all = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => (t.data ?? t.textSpan?.toPlainText() ?? '').toLowerCase())
        .join('\n');
    for (final bad in ['adb', ' pull', 'lv_', 'scrcpy', 'stat ']) {
      expect(all.contains(bad), isFalse, reason: 'aparece "$bad"');
    }
  });
}

class _TempDir {
  final Directory dir;
  _TempDir(this.dir);
  static _TempDir make() => _TempDir(Directory.systemTemp.createTempSync('home_page_'));
  String get path => dir.path;
  void cleanup() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  }
}
