// Bloque B: copiando, cancelar, resultado, desconexión, errores del PC,
// cerrar la ventana, pantalla del móvil y ajustes. Todo con móvil simulado.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/copy/copy_service.dart';
import 'package:photo_organizer_pc/core/copy/format.dart';
import 'package:photo_organizer_pc/core/copy/safe_copier.dart';
import 'package:photo_organizer_pc/core/settings/settings_store.dart';
import 'package:photo_organizer_pc/features/home/presentation/home_view_model.dart';

import '../../support/fake_adb.dart';
import '../../support/fake_phone.dart';
import '../../support/ui_harness.dart';

void _tryDelete(Directory d) {
  try {
    d.deleteSync(recursive: true);
  } catch (_) {}
}

class _Pause {
  bool reachedFlag = false;
  bool released = false;
  Future<void> get reached async {
    while (!reachedFlag) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  void release() => released = true;
}

void main() {
  tearDownAll(() => cleanUiTemps(last: true));
  late Directory out;
  late FakeAdb adb;

  setUp(() {
    out = Directory.systemTemp.createTempSync('blockb_');
    adb = FakePhone.standard().adb;
  });
  tearDown(() => out.deleteSync(recursive: true));

  List<File> partFiles() => out
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.part'))
      .toList();

  Future<Harness> open(WidgetTester tester,
      {FolderOpener? opener, CopyService? service, PhoneScreenLauncher? launcher}) async {
    final h = makeVm(adb,
        destination: out.path, opener: opener, service: service, launcher: launcher);
    addTearDown(() => _tryDelete(h.tmp));
    await pumpApp(tester, h.vm);
    await tester.runAsync(() => h.vm.init());
    await settle(tester, vm: h.vm);
    return h;
  }

  /// Espera (en tiempo real) a que se cumpla algo.
  Future<void> until(WidgetTester tester, bool Function() cond) async {
    for (var i = 0; i < 400 && !cond(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(cond(), isTrue, reason: 'no se cumplió a tiempo');
  }

  /// Detiene la copia dentro del pull número [n] hasta que se llame a
  /// `release`. Se espera con comprobaciones (no con Completer) porque el
  /// reloj falso de los tests no mueve los futuros creados fuera de runAsync.
  _Pause pauseAt(int n) {
    final pause = _Pause();
    var count = 0;
    adb.onPullStart = (_) async {
      if (++count == n) {
        pause.reachedFlag = true;
        while (!pause.released) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }
    };
    return pause;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).first);
    await tester.pump();
  }

  group('copiando', () {
    testWidgets('muestra progreso, archivos, archivo actual y Cancelar; no deja tocar las opciones',
        (tester) async {
      final h = await open(tester);
      final pause = pauseAt(3);
      await tester.runAsync(() async {
        unawaited(h.vm.copyNow());
        await pause.reached;
      });
      await tester.pump();
      expect(h.vm.isBusy, isTrue);
      expect(find.text('Copiando'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
      expect(find.textContaining('3 de 6 archivos'), findsOneWidget);
      expect(find.textContaining('Ahora: '), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Copiar 6 archivos · 0 B'), findsNothing);

      // Las opciones no responden.
      await tester.tap(find.text('Capturas de pantalla'), warnIfMissed: false);
      await tester.pump();
      expect(h.vm.selected, isNot(contains(MediaSourceKind.screenshots)));
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Actualizar')).onPressed,
          isNull);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Ver la pantalla del móvil')).onPressed,
          isNull);
      // Se ve desactivado: color apagado, distinto del activo.
      final ctx = tester.element(find.text('Actualizar'));
      final disabled = Theme.of(ctx).textButtonTheme.style!.foregroundColor!
          .resolve({WidgetState.disabled});
      final enabled = Theme.of(ctx).textButtonTheme.style!.foregroundColor!.resolve({});
      expect(disabled, isNot(enabled));

      pause.release();
      await settle(tester, vm: h.vm, until: () => h.vm.report != null);
      expect(h.vm.report!.copied, 6);
    });

    testWidgets('el tiempo restante se calcula con lo que de verdad se copia', (tester) async {
      final h = await open(tester);
      h.vm.isBusy = true;
      h.vm.toCopyBytes = 1000 * 1024 * 1024;
      h.vm.progress = const CopyProgress(
          index: 10, total: 100, fileName: 'a.jpg', fileTotal: 1, fileBytes: 0,
          bytesDone: 200 * 1024 * 1024, bytesTotal: 1000 * 1024 * 1024);
      h.vm.fakeElapsed = const Duration(seconds: 1);
      expect(h.vm.remainingEstimate, isNull, reason: 'muy pronto para estimar');
      h.vm.fakeElapsed = const Duration(seconds: 60);
      // 200 MB en 60 s → 800 MB restantes a 3,3 MB/s = 240 s = 4 min
      expect(h.vm.remainingEstimate, 'unos 4 minutos');
      // Lo ya existente no cuenta como velocidad.
      h.vm.progress = const CopyProgress(
          index: 10, total: 100, fileName: 'a.jpg', fileTotal: 1, fileBytes: 0,
          bytesDone: 200 * 1024 * 1024, bytesTotal: 1000 * 1024 * 1024,
          skippedBytes: 100 * 1024 * 1024);
      expect(h.vm.remainingEstimate, 'unos 9 minutos');
      h.vm.isBusy = false;
    });

    test('textos del tiempo restante', () {
      expect(remainingText(const Duration(seconds: 20)), 'menos de un minuto');
      expect(remainingText(const Duration(seconds: 61)), 'unos 1 minuto');
      expect(remainingText(const Duration(minutes: 12)), 'unos 12 minutos');
      expect(remainingText(const Duration(minutes: 60)), 'unas 1 hora');
      expect(remainingText(const Duration(minutes: 125)), 'unas 2 horas y 5 minutos');
    });
  });

  group('cancelar', () {
    testWidgets('conserva lo copiado, explica que se puede seguir y sigue donde iba',
        (tester) async {
      final h = await open(tester);
      final pause = pauseAt(3);
      await tester.runAsync(() async {
        unawaited(h.vm.copyNow());
        await pause.reached;
      });
      await tester.pump();
      await tapText(tester, 'Cancelar');
      expect(find.text('Cancelando…'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Cancelar')).onPressed,
          isNull, reason: 'no se puede pulsar dos veces');
      pause.release();
      await settle(tester, vm: h.vm, until: () => h.vm.report != null);

      expect(find.text('Copia cancelada'), findsOneWidget);
      expect(find.textContaining('Se conserva'), findsNothing); // (texto exacto abajo)
      expect(find.textContaining('Lo que ya estaba copiado se conserva'), findsOneWidget);
      expect(find.textContaining('empezará donde lo dejaste'), findsOneWidget);
      expect(find.text('Seguir copiando'), findsOneWidget);
      expect(partFiles(), isEmpty);
      final done = h.vm.report!.copied;
      expect(done, 2);

      adb.onPullStart = null;
      final before = adb.pulled.length;
      await tapText(tester, 'Seguir copiando');
      await settle(tester, vm: h.vm, until: () => h.vm.report?.isComplete == true);
      expect(h.vm.report!.copied, 4);
      expect(h.vm.report!.skipped, 2, reason: 'lo ya copiado se salta');
      expect(adb.pulled.length - before, 4, reason: 'solo se vuelve a pedir lo que faltaba');
      expect(find.text('Copia terminada'), findsOneWidget);
    });
  });

  group('resultado', () {
    testWidgets('terminada: cuenta y «Abrir carpeta» como acción principal', (tester) async {
      final opened = <String>[];
      final h = await open(tester, opener: (d) async => opened.add(d));
      await act(tester, h.vm, () => h.vm.copyNow());
      expect(find.text('Copia terminada'), findsOneWidget);
      expect(find.text('Copiados: 6'), findsOneWidget);
      expect(find.text('Ya existentes: 0'), findsOneWidget);
      expect(find.text('Fallidos: 0'), findsOneWidget);
      final open_ = find.widgetWithText(FilledButton, 'Abrir carpeta');
      expect(open_, findsOneWidget, reason: 'es el botón principal');
      expect(find.text('Reintentar'), findsNothing);
      // El formulario y la barra de copiar no estorban.
      expect(find.text('Qué copiar'), findsNothing);
      await tester.tap(open_);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(opened, [out.path]);

      await tapText(tester, 'Hecho');
      expect(find.text('Qué copiar'), findsOneWidget);
      expect(find.text('Copia terminada'), findsNothing);
    });

    testWidgets('si ya estaba todo, lo dice', (tester) async {
      final h = await open(tester);
      await act(tester, h.vm, () => h.vm.copyNow());
      await tapText(tester, 'Hecho');
      await act(tester, h.vm, () => h.vm.resumeCopy());
      expect(find.text('Todo estaba ya copiado'), findsOneWidget);
      expect(find.text('Ya existentes: 6'), findsOneWidget);
    });

    testWidgets('fallidos: con su motivo en español y «Reintentar»', (tester) async {
      final key = '${FakePhone.internal}/DCIM/Camera/VID_20260221_030000.mp4';
      final saved = adb.contents.remove(key)!;
      final h = await open(tester);
      await act(tester, h.vm, () => h.vm.copyNow());
      expect(find.text('Copia terminada con problemas'), findsOneWidget);
      expect(find.text('Fallidos: 1'), findsOneWidget);
      expect(find.textContaining('VID_20260221_030000.mp4'), findsWidgets);
      expect(find.textContaining('El archivo ya no está en el móvil.'), findsOneWidget);
      expect(find.textContaining('adb'), findsNothing, reason: 'sin jerga técnica a la vista');
      expect(find.widgetWithText(FilledButton, 'Abrir carpeta'), findsOneWidget);

      adb.contents[key] = saved;
      await tapText(tester, 'Reintentar');
      await settle(tester, vm: h.vm, until: () => h.vm.report != null && !h.vm.isBusy);
      expect(h.vm.report!.copied, 1);
      expect(h.vm.report!.skipped, 5);
      expect(find.text('Copia terminada'), findsOneWidget);
    });
  });

  group('desconexión', () {
    testWidgets('dice cuántos quedan y al reconectar ofrece «Seguir copiando»', (tester) async {
      final h = await open(tester);
      var n = 0;
      adb.onPullStart = (_) async {
        if (++n == 3) {
          adb.device = const DeviceInfo(DeviceStatus.noDevice);
          adb.forcedResult = const PullResult(ok: false, error: 'no devices/emulators found');
        }
      };
      await act(tester, h.vm, () => h.vm.copyNow());
      expect(find.text('Se ha desconectado el móvil'), findsOneWidget);
      expect(find.textContaining('Quedan 4 archivos por copiar'), findsOneWidget);
      expect(partFiles(), isEmpty);

      // El móvil sigue sin estar: se ve el estado, sin botón para seguir.
      await act(tester, h.vm, () => h.vm.refreshDevice());
      expect(find.text('Seguir copiando'), findsNothing);
      expect(find.textContaining('aparecerá cuando el móvil vuelva'), findsOneWidget);
      expect(find.text('Se ha desconectado el móvil'), findsOneWidget,
          reason: 'el resultado no desaparece al perder el móvil');

      // Vuelve a conectarse.
      adb.device = const DeviceInfo(DeviceStatus.ready, serial: 'FAKE', model: 'Fake');
      adb.forcedResult = null;
      adb.onPullStart = null;
      await act(tester, h.vm, () => h.vm.refreshDevice());
      expect(find.text('Seguir copiando'), findsOneWidget);
      expect(find.text('Móvil conectado de nuevo'), findsOneWidget);
      expect(find.text('Se ha desconectado el móvil'), findsNothing);
      expect(find.textContaining('Quedan 4 archivos por copiar'), findsOneWidget);
      expect(find.textContaining('Vuelve a conectar'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Seguir copiando'), findsOneWidget);
      final before = adb.pulled.length;
      await tapText(tester, 'Seguir copiando');
      await settle(tester, vm: h.vm, until: () => h.vm.report?.isComplete == true);
      expect(h.vm.report!.copied, 4);
      expect(h.vm.report!.skipped, 2);
      expect(adb.pulled.length - before, 4);
    });
  });

  group('problemas del PC', () {
    testWidgets('disco lleno: dice qué hacer', (tester) async {
      final h = await open(tester);
      var n = 0;
      adb.onPullStart = (_) async {
        if (++n == 3) {
          adb.forcedResult = const PullResult(
              ok: false, error: 'adb: error: failed to copy: No space left on device');
        }
      };
      await act(tester, h.vm, () => h.vm.copyNow());
      expect(find.text('El disco de destino está lleno'), findsOneWidget);
      expect(find.textContaining('Libera espacio o elige otra carpeta'), findsOneWidget);
      expect(find.textContaining('Quedan 4 archivos por copiar'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Cambiar carpeta'), findsOneWidget,
          reason: 'lo principal es cambiar de carpeta');
      expect(find.widgetWithText(OutlinedButton, 'Seguir copiando'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Seguir copiando'), findsNothing);
      expect(find.text('Fallidos: 0'), findsOneWidget, reason: 'no se cuenta como fallo de un archivo');
      expect(partFiles(), isEmpty);
    });

    testWidgets('la carpeta de destino ya no existe a mitad', (tester) async {
      final sub = Directory(p.join(out.path, 'disco'))..createSync();
      final h = makeVm(adb, destination: sub.path);
      addTearDown(() => _tryDelete(h.tmp));
      await pumpApp(tester, h.vm);
      await tester.runAsync(() => h.vm.init());
      await settle(tester, vm: h.vm);
      var n = 0;
      adb.onPullStart = (_) async {
        if (++n == 3) sub.deleteSync(recursive: true);
      };
      await act(tester, h.vm, () => h.vm.copyNow());
      expect(find.text('No se encuentra la carpeta de destino'), findsOneWidget);
      expect(find.textContaining('Comprueba que el disco sigue conectado o elige otra carpeta'),
          findsOneWidget);
      expect(find.text('Cambiar carpeta'), findsOneWidget);
    });

    testWidgets('sin permiso para escribir', (tester) async {
      final svc = CopyService(adb,
          copier: SafeCopier(adb, writeProbe: (_) async {
            throw const FileSystemException('x', '', OSError('Acceso denegado', 5));
          }));
      final h = await open(tester, service: svc);
      adb.forcedResult = const PullResult(ok: false, error: 'adb: error: failed to copy');
      await act(tester, h.vm, () => h.vm.copyNow());
      expect(find.text('No se puede escribir en la carpeta de destino'), findsOneWidget);
      expect(find.textContaining('Elige otra carpeta'), findsWidgets);
    });

    testWidgets('al empezar, si la carpeta guardada ya no sirve, lo dice y pide otra', (tester) async {
      var asked = 0;
      final h = makeVm(adb,
          destination: p.join(out.path, 'pubspec_dir', 'x'),
          picker: ({String? initialDirectory}) async {
            asked++;
            return null;
          });
      addTearDown(() => _tryDelete(h.tmp));
      File(p.join(out.path, 'pubspec_dir', 'pubspec.yaml'))
        ..createSync(recursive: true)
        ..writeAsStringSync('name: x');
      await pumpApp(tester, h.vm);
      await tester.runAsync(() => h.vm.init());
      await settle(tester, vm: h.vm);
      await act(tester, h.vm, () => h.vm.copyNow());
      expect(asked, 1);
      expect(find.textContaining('La carpeta de destino ya no sirve'), findsOneWidget);
    });
  });

  group('cerrar la ventana', () {
    Future<String?> requestExit(WidgetTester tester) async {
      String? response;
      await tester.runAsync(() async {
        final done = Completer<void>();
        const codec = JSONMethodCodec();
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/platform',
          codec.encodeMethodCall(const MethodCall('System.requestAppExit', {'type': 'cancelable'})),
          (data) {
            response = (codec.decodeEnvelope(data!) as Map)['response'] as String?;
            done.complete();
          },
        );
        // Mientras el diálogo está abierto, la respuesta tarda: se bombea.
        unawaited(Future<void>.delayed(const Duration(milliseconds: 1)));
        await Future.any([done.future, Future<void>.delayed(const Duration(milliseconds: 50))]);
      });
      return response;
    }

    testWidgets('sin copia en marcha se cierra sin preguntar', (tester) async {
      await open(tester);
      expect(await requestExit(tester), 'exit');
      expect(find.text('Hay una copia en marcha'), findsNothing);
    });

    testWidgets('con copia en marcha pregunta; «Seguir copiando» la deja; «Cerrar» la para limpia',
        (tester) async {
      final h = await open(tester);
      final pause = pauseAt(3);
      await tester.runAsync(() async {
        unawaited(h.vm.copyNow());
        await pause.reached;
      });
      await tester.pump();

      // Primera vez: se queda.
      String? r1;
      const codec = JSONMethodCodec();
      void ask(void Function(String?) cb) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            'flutter/platform',
            codec.encodeMethodCall(const MethodCall('System.requestAppExit', {'type': 'cancelable'})),
            (d) => cb((codec.decodeEnvelope(d!) as Map)['response'] as String?),
          );
      ask((v) => r1 = v);
      await tester.pump();
      await tester.pump();
      expect(find.text('Hay una copia en marcha'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Seguir copiando'), findsOneWidget,
          reason: 'el botón destacado es seguir copiando');
      expect(find.widgetWithText(OutlinedButton, 'Cerrar y parar la copia'), findsOneWidget);
      await tester.tap(find.text('Seguir copiando'));
      await tester.pumpAndSettle();
      expect(r1, 'cancel');
      expect(h.vm.isBusy, isTrue, reason: 'la copia sigue');

      // Segunda vez: cierra y para.
      String? r2;
      ask((v) => r2 = v);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Cerrar y parar la copia'));
      await tester.pump();
      pause.release();
      await until(tester, () => r2 != null);
      expect(r2, 'exit');
      expect(h.vm.isBusy, isFalse);
      expect(h.vm.report!.cancelled, isTrue);
      expect(partFiles(), isEmpty, reason: 'ningún archivo a medias');
    });
  });

  group('pantalla del móvil', () {
    testWidgets('si falla, lo dice en la pantalla', (tester) async {
      final h = await open(tester, launcher: () async => throw Exception('scrcpy: no device'));
      await tapText(tester, 'Ver la pantalla del móvil');
      await settle(tester, vm: h.vm);
      expect(find.textContaining('No se ha podido abrir la pantalla del móvil'), findsOneWidget);
      expect(find.textContaining('scrcpy: no device'), findsNothing, reason: 'el detalle va plegado');
    });

    testWidgets('pulsar varias veces seguidas abre una sola ventana', (tester) async {
      var launches = 0;
      final gate = Completer<void>();
      final h = await open(tester, launcher: () async {
        launches++;
        await gate.future;
      });
      await tester.runAsync(() async {
        for (var i = 0; i < 5; i++) {
          unawaited(h.vm.openPhoneScreen());
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      await tester.pump();
      expect(launches, 1);
      expect(h.vm.openingPhoneScreen, isTrue);
      gate.complete();
      await settle(tester, vm: h.vm);
      expect(h.vm.openingPhoneScreen, isFalse);
    });
  });

  group('ajustes', () {
    testWidgets('solo el tema: sistema, claro u oscuro, y se recuerda', (tester) async {
      final h = await open(tester);
      await tester.tap(find.byTooltip('Ajustes'));
      await tester.pumpAndSettle();
      expect(find.text('Tema'), findsOneWidget);
      expect(find.text('Sistema'), findsOneWidget);
      expect(find.text('Claro'), findsOneWidget);
      expect(find.text('Oscuro'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Checkbox)),
          findsNothing,
          reason: 'no hay más opciones');

      await tester.tap(find.text('Oscuro'));
      await tester.pumpAndSettle();
      expect(h.vm.themeMode, ThemeMode.dark);
      expect(Theme.of(tester.element(find.byType(AlertDialog))).brightness, Brightness.dark);
      await until(tester, () => h.vm.settings.file.readAsStringSync().contains('"theme": "dark"'));
      expect(await tester.runAsync(() => h.vm.settings.loadTheme()), 'dark');
    });

    test('el tema se guarda junto a la carpeta sin pisarla', () async {
      final f = File(p.join(out.path, 's.json'));
      final s = SettingsStore(file: f);
      await s.saveDestination('D:/x');
      await s.saveTheme('light');
      expect(await s.loadTheme(), 'light');
      expect(await s.loadDestination(), 'D:/x');
      f.writeAsStringSync(jsonEncode({'theme': 'rosa'}));
      expect(await s.loadTheme(), 'system');
    });
  });
}
