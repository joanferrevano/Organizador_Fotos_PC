// Imágenes de la pantalla (golden tests) con datos inventados y la fuente real.
// Para regenerarlas:  flutter test --update-goldens test/features/home/home_golden_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/features/home/presentation/home_view_model.dart';
import 'dart:async';

import '../../support/fake_adb.dart';
import '../../support/fake_phone.dart';
import '../../support/ui_harness.dart';

const _dest = r'D:\Copias del móvil';
const normal = Size(1100, 1150);
const small = Size(480, 1500);
const qhd = Size(2560, 1440);

void main() {
  var hasFont = false;
  setUpAll(() async => hasFont = await loadRealFont());

  Future<void> shot(WidgetTester tester, String name) async {
    if (!hasFont) {
      markTestSkipped('No está la fuente Segoe UI: no se generan imágenes.');
      return;
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../goldens/$name.png'));
  }

  Future<HomeViewModel> ready(WidgetTester tester, {Size size = normal, ThemeMode mode = ThemeMode.light, bool extras = true}) async {
    final phone = FakePhone.showcase();
    final h = makeVm(phone.adb, destination: _dest);
    await pumpApp(tester, h.vm, size: size, mode: mode);
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    if (extras) {
      await act(tester, h.vm, () {
        h.vm.toggleSource(MediaSourceKind.whatsappReceived, true);
        h.vm.toggleSource(MediaSourceKind.screenshots, true);
      });
    }
    return h.vm;
  }

  group('sin móvil', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(mode.name, (tester) async {
        final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.noDevice);
        final h = makeVm(adb, destination: _dest);
        await pumpApp(tester, h.vm, mode: mode);
        await tester.runAsync(() => h.vm.init());
        await settle(tester, vm: h.vm);
        await shot(tester, 'sin_movil_${mode.name}');
      });
    }
  });

  testWidgets('sin autorizar (claro)', (tester) async {
    final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.unauthorized);
    final h = makeVm(adb, destination: _dest);
    await pumpApp(tester, h.vm);
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    await shot(tester, 'sin_autorizar_claro');
  });

  testWidgets('analizando (claro)', (tester) async {
    final phone = FakePhone.showcase();
    final gate = Completer<void>();
    phone.adb.listGate = gate.future;
    final h = makeVm(phone.adb, destination: _dest);
    await pumpApp(tester, h.vm);
    await tester.runAsync(() => h.vm.init());
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.vm.analyzing, isTrue);
    await shot(tester, 'analizando_claro');
    gate.complete();
    await settle(tester);
  });

  testWidgets('listo para copiar (claro)', (tester) async {
    await ready(tester);
    await shot(tester, 'listo_claro');
  });

  testWidgets('listo para copiar (oscuro)', (tester) async {
    await ready(tester, mode: ThemeMode.dark);
    await shot(tester, 'listo_oscuro');
  });

  testWidgets('listo, ventana pequeña (claro)', (tester) async {
    await ready(tester, size: small);
    await shot(tester, 'listo_pequena_claro');
  });

  testWidgets('listo, ventana pequeña (oscuro)', (tester) async {
    await ready(tester, size: small, mode: ThemeMode.dark);
    await shot(tester, 'listo_pequena_oscuro');
  });

  testWidgets('listo, 1440p (claro)', (tester) async {
    await ready(tester, size: qhd);
    await shot(tester, 'listo_1440p_claro');
  });

  testWidgets('otras carpetas y detalle desplegados (claro)', (tester) async {
    await ready(tester, size: const Size(1100, 1700));
    await tester.tap(find.text('Otras carpetas'));
    await tester.pump();
    await tester.tap(find.text('Ver detalle'));
    await tester.pump();
    await tester.tap(find.text('Más opciones'));
    await tester.pump();
    await shot(tester, 'desplegado_claro');
  });

  testWidgets('sin destino elegido: explica por qué no se puede copiar', (tester) async {
    final phone = FakePhone.showcase();
    final h = makeVm(phone.adb);
    await pumpApp(tester, h.vm);
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    await shot(tester, 'sin_destino_claro');
  });
}
