// Imágenes de la pantalla (golden tests) con datos inventados y la fuente real.
// ignore_for_file: invalid_use_of_protected_member
// Regenerar:  flutter test --update-goldens test/features/home/home_golden_test.dart
// (hace falta FLUTTER_ROOT para cargar los iconos).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/features/home/presentation/home_view_model.dart';

import '../../support/fake_adb.dart';
import '../../support/fake_phone.dart';
import '../../support/ui_harness.dart';

const _dest = r'D:\Copias del móvil';
const normal = Size(1100, 800); // ventana por defecto
const small = Size(480, 1500); // estrecha (alta para ver todo)
const qhd = Size(2560, 1440);

void main() {
  tearDownAll(() => cleanUiTemps(last: true));
  var hasFont = false;
  setUpAll(() async => hasFont = await loadRealFont());

  Future<void> shot(WidgetTester tester, String name) async {
    if (!hasFont) {
      markTestSkipped('No está la fuente Segoe UI: no se generan imágenes.');
      return;
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../goldens/$name.png'));
  }

  const modes = {'claro': ThemeMode.light, 'oscuro': ThemeMode.dark};

  Future<HomeViewModel> ready(WidgetTester tester,
      {Size size = normal, ThemeMode mode = ThemeMode.light, bool extras = true, String? dest = _dest, double scale = 1}) async {
    final h = makeVm(FakePhone.showcase().adb, destination: dest);
    await pumpApp(tester, h.vm, size: size, mode: mode, textScale: scale);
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

  for (final m in modes.entries) {
    group(m.key, () {
      testWidgets('listo 1100x800', (tester) async {
        await ready(tester, mode: m.value);
        await shot(tester, 'listo_1100x800_${m.key}');
      });
      testWidgets('listo 480 px', (tester) async {
        await ready(tester, size: small, mode: m.value);
        await shot(tester, 'listo_480_${m.key}');
      });
      testWidgets('listo 1440p', (tester) async {
        await ready(tester, size: qhd, mode: m.value);
        await shot(tester, 'listo_1440p_${m.key}');
      });
      testWidgets('sin móvil 1100x800', (tester) async {
        final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.noDevice);
        final h = makeVm(adb, destination: _dest);
        await pumpApp(tester, h.vm, mode: m.value);
        await tester.runAsync(() => h.vm.init());
        await settle(tester, vm: h.vm);
        await shot(tester, 'sin_movil_1100x800_${m.key}');
      });
      testWidgets('sin móvil 480 px', (tester) async {
        final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.noDevice);
        final h = makeVm(adb, destination: _dest);
        await pumpApp(tester, h.vm, size: const Size(480, 800), mode: m.value);
        await tester.runAsync(() => h.vm.init());
        await settle(tester, vm: h.vm);
        await shot(tester, 'sin_movil_480_${m.key}');
      });
    });
  }

  testWidgets('sin permiso 1100x800 (claro)', (tester) async {
    final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.unauthorized);
    final h = makeVm(adb, destination: _dest);
    await pumpApp(tester, h.vm);
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    await shot(tester, 'sin_permiso_1100x800_claro');
  });

  testWidgets('sin permiso con la ayuda desplegada (oscuro)', (tester) async {
    final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.unauthorized);
    final h = makeVm(adb, destination: _dest);
    await pumpApp(tester, h.vm, mode: ThemeMode.dark);
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    await tester.tap(find.text('Cómo activar la depuración USB'));
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, 'sin_permiso_ayuda_1100x800_oscuro');
  });

  testWidgets('leyendo el móvil por primera vez (claro)', (tester) async {
    final phone = FakePhone.showcase();
    final gate = Completer<void>();
    phone.adb.listGate = gate.future;
    final h = makeVm(phone.adb, destination: _dest);
    await pumpApp(tester, h.vm);
    await tester.runAsync(() => h.vm.init());
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.vm.reading, isTrue);
    await shot(tester, 'leyendo_1100x800_claro');
    gate.complete();
    await settle(tester, vm: h.vm);
  });

  testWidgets('una fecha elegida: mes (claro)', (tester) async {
    final vm = await ready(tester);
    await act(tester, vm, () {
      vm.setDateMode(DateMode.month);
      vm.setYear(2026);
      vm.setMonth(3);
    });
    await shot(tester, 'fecha_mes_1100x800_claro');
  });

  testWidgets('sin carpeta de destino (claro)', (tester) async {
    await ready(tester, dest: null);
    await shot(tester, 'sin_destino_1100x800_claro');
  });

  testWidgets('todo desplegado (claro)', (tester) async {
    await ready(tester, size: const Size(1100, 1100));
    await tester.tap(find.text('Otras carpetas'));
    await tester.pump();
    await tester.tap(find.text('Ver detalle'));
    await tester.pump();
    await tester.tap(find.text('Más opciones'));
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, 'desplegado_1100x1100_claro');
  });

  // ------------------------------------------- texto ampliado de Windows

  for (final scale in [1.25, 1.5]) {
    final tag = (scale * 100).round();
    for (final m in modes.entries) {
      testWidgets('listo con texto al $tag % (${m.key})', (tester) async {
        await ready(tester, mode: m.value, scale: scale);
        await shot(tester, 'listo_texto${tag}_1100x800_${m.key}');
      });
    }
    testWidgets('sin móvil con texto al $tag %', (tester) async {
      final adb = FakeAdb()..device = const DeviceInfo(DeviceStatus.noDevice);
      final h = makeVm(adb, destination: _dest);
      await pumpApp(tester, h.vm, textScale: scale);
      await tester.runAsync(() => h.vm.init());
      await settle(tester, vm: h.vm);
      await shot(tester, 'sin_movil_texto${tag}_1100x800_claro');
    });
  }

  // ------------------------------------------------------------ bloque B

  const gb = 1024 * 1024 * 1024;

  CopyReport report({
    int copied = 0,
    int skipped = 0,
    int pending = 0,
    bool cancelled = false,
    bool deviceLost = false,
    StopReason? stop,
    List<FailedFile> failed = const [],
  }) =>
      CopyReport(_dest)
        ..copied = copied
        ..skipped = skipped
        ..pending = pending
        ..cancelled = cancelled
        ..deviceLost = deviceLost
        ..stopReason = stop
        ..failed.addAll(failed);

  Future<HomeViewModel> withState(
      WidgetTester tester, ThemeMode mode, void Function(HomeViewModel) set) async {
    final vm = await ready(tester, mode: mode);
    set(vm);
    vm.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500)); // acaban las animaciones
    return vm;
  }

  void copying(HomeViewModel vm, {bool cancelling = false}) {
    vm.isBusy = true;
    vm.isCancelling = cancelling;
    vm.toCopyBytes = (8.8 * gb).round();
    vm.progress = CopyProgress(
        index: 143,
        total: 923,
        fileName: 'IMG_20260314_101532.jpg',
        fileBytes: 1200000,
        fileTotal: 4200000,
        bytesDone: (2.9 * gb).round(),
        bytesTotal: (8.8 * gb).round());
    vm.fakeElapsed = const Duration(minutes: 6);
  }

  final states = <String, void Function(HomeViewModel)>{
    'copiando': (vm) => copying(vm),
    'cancelando': (vm) => copying(vm, cancelling: true),
    'resultado_ok': (vm) => vm.report = report(copied: 918, skipped: 5),
    'resultado_fallidos': (vm) => vm.report = report(copied: 920, skipped: 0, failed: const [
          FailedFile('IMG_20260302_190144.jpg', 'El archivo ya no está en el móvil.', 'No such file'),
          FailedFile('VID_20260302_190212.mp4', 'El móvil no deja leer este archivo.', 'Permission denied'),
          FailedFile('IMG_20260311_083020.jpg', 'La copia quedó incompleta y se ha descartado.', 'Tamaño esperado 4 B'),
        ]),
    'cancelada': (vm) => vm.report = report(copied: 312, pending: 611, cancelled: true),
    'desconectado': (vm) {
      vm.device = const DeviceInfo(DeviceStatus.noDevice);
      vm.report = report(copied: 223, pending: 700, deviceLost: true);
    },
    'reconectado': (vm) => vm.report = report(copied: 223, pending: 700, deviceLost: true),
    'disco_lleno': (vm) =>
        vm.report = report(copied: 540, pending: 383, stop: StopReason.diskFull),
    'carpeta_perdida': (vm) =>
        vm.report = report(copied: 540, pending: 383, stop: StopReason.destinationMissing),
    'sin_permiso_escritura': (vm) =>
        vm.report = report(copied: 0, pending: 923, stop: StopReason.noPermission),
    'error_pantalla_movil': (vm) {
      vm.phoneScreenError = 'No se ha podido abrir la pantalla del móvil. '
          'Comprueba que el móvil sigue conectado y desbloqueado.';
      vm.phoneScreenDetail = 'scrcpy: no device found';
    },
  };

  for (final m in modes.entries) {
    for (final e in states.entries) {
      testWidgets('${e.key} (${m.key})', (tester) async {
        await withState(tester, m.value, e.value);
        if (e.key == 'copiando') {
          expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Actualizar')).onPressed, isNull);
          expect(tester.renderObject<RenderParagraph>(find.text('Actualizar')).text.style?.color?.a, closeTo(0.55, 0.01));
        }
        await shot(tester, '${e.key}_1100x800_${m.key}');
      });
    }

    testWidgets('cerrar con copia en marcha (${m.key})', (tester) async {
      await withState(tester, m.value, (vm) => copying(vm));
      const codec = JSONMethodCodec();
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/platform',
        codec.encodeMethodCall(const MethodCall('System.requestAppExit', {'type': 'cancelable'})),
        (_) {},
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Hay una copia en marcha'), findsOneWidget);
      await shot(tester, 'cerrar_copiando_1100x800_${m.key}');
    });

    testWidgets('ajustes (${m.key})', (tester) async {
      await ready(tester, mode: m.value);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Tema'), findsOneWidget);
      await shot(tester, 'ajustes_1100x800_${m.key}');
    });
  }
}
