import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/copy/copy_service.dart';
import 'package:photo_organizer_pc/core/settings/destination_guard.dart';
import 'package:photo_organizer_pc/core/settings/settings_store.dart';
import 'package:photo_organizer_pc/features/home/presentation/home_view_model.dart';
import 'package:photo_organizer_pc/main.dart';
import 'package:photo_organizer_pc/theme/app_theme.dart';
import 'package:provider/provider.dart';

import 'fake_adb.dart';

/// Carga la fuente real del sistema (Segoe UI) para que las imágenes de
/// prueba muestren texto legible. Devuelve false si no está disponible.
Future<bool> loadRealFont() async {
  const base = r'C:\Windows\Fonts';
  final regular = File(p.join(base, 'segoeui.ttf'));
  if (!regular.existsSync()) return false;
  Future<ByteData> bytes(String f) async =>
      ByteData.sublistView(await File(p.join(base, f)).readAsBytes());
  final loader = FontLoader('Segoe UI')
    ..addFont(bytes('segoeui.ttf'))
    ..addFont(bytes('segoeuib.ttf'))
    ..addFont(bytes('segoeuisl.ttf'));
  await loader.load();
  // Iconos: la fuente de Material que viene con Flutter.
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = root == null
      ? null
      : File(p.join(root, 'bin', 'cache', 'artifacts', 'material_fonts', 'materialicons-regular.otf'));
  if (icons != null && icons.existsSync()) {
    final il = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await il.load();
  }
  AppTheme.fontFamily = 'Segoe UI';
  return true;
}

class Harness {
  final HomeViewModel vm;
  final Directory tmp;
  Harness(this.vm, this.tmp);
}

/// ViewModel con móvil simulado, sin temporizadores ni selector real.
Harness makeVm(
  FakeAdb adb, {
  String? destination,
  int? freeBytes = 180 * 1024 * 1024 * 1024,
  Future<String?> Function({String? initialDirectory})? picker,
  PhoneScreenLauncher? launcher,
  FolderOpener? opener,
  CopyService? service,
  ThemeMode mode = ThemeMode.light,
  DateTime? now,
}) {
  final tmp = Directory.systemTemp.createTempSync('ui_');
  addTearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });
  final file = File(p.join(tmp.path, 'settings.json'));
  if (destination != null) {
    file.writeAsStringSync('{"destination": ${_json(destination)}}');
  }
  final vm = HomeViewModel(
    adb: adb,
    service: service,
    openFolderOnPc: opener ?? (_) async {},
    settings: SettingsStore(file: file),
    guard: DestinationGuard(exeDir: p.join(tmp.path, 'exe')),
    pickFolder: picker ?? ({String? initialDirectory}) async => null,
    freeSpace: (_) async => freeBytes,
    pollInterval: null,
    launchPhoneScreen: launcher ?? () async {},
    clock: () => now ?? DateTime(2026, 3, 28, 12),
  );
  vm.themeMode = mode;
  return Harness(vm, tmp);
}

String _json(String s) => '"${s.replaceAll(r'\', r'\\')}"';

/// Monta la app completa con ese ViewModel.
Future<void> pumpApp(
  WidgetTester tester,
  HomeViewModel vm, {
  Size size = const Size(1100, 800),
  ThemeMode mode = ThemeMode.light,
  double textScale = 1,
}) async {
  vm.themeMode = mode;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // init() lee el tema guardado: se guarda el pedido para que no lo pise.
  await tester.runAsync(() => vm.settings.saveTheme(mode == ThemeMode.dark
      ? 'dark'
      : mode == ThemeMode.light
          ? 'light'
          : 'system'));
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<HomeViewModel>.value(
      value: vm,
      child: Builder(
        builder: (context) => AppShell(
          themeMode: context.select<HomeViewModel, ThemeMode>((v) => v.themeMode),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Deja que termine el trabajo asíncrono (leer el móvil, contar archivos).
/// Todo ocurre en tiempo real dentro de runAsync, como en la app de verdad.
Future<void> settle(WidgetTester tester,
    {HomeViewModel? vm, bool Function()? until}) async {
  for (var i = 0; i < 600; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump();
    final idle = vm == null || (!vm.reading && !vm.isBusy);
    if (i >= 2 && idle && (until == null || until())) break;
  }
  // Deja terminar las animaciones (casillas, desplegables).
  await tester.pump(const Duration(milliseconds: 400));
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump(const Duration(milliseconds: 50));
}

/// Hace algo con el ViewModel (marcar una casilla…) en tiempo real y espera.
Future<void> act(WidgetTester tester, HomeViewModel vm, FutureOr<void> Function() fn) async {
  await tester.runAsync(() async => fn());
  await settle(tester, vm: vm);
}
