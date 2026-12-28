import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/adb/adb_service.dart';

const _wa = '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media';
const _waImages = '$_wa/WhatsApp Images';

/// Simula `adb`: responde según el comando de shell que recibe.
class _Runner {
  final calls = <List<String>>[];
  final Map<String, String> shellOutputs; // comando exacto -> salida
  String devices;

  _Runner(this.shellOutputs, {this.devices = ''});

  Future<ProcessResult> call(String exe, List<String> args) async {
    calls.add(args);
    if (args.contains('devices')) return ProcessResult(1, 0, devices, '');
    final cmd = args.last;
    final out = shellOutputs[cmd];
    if (out == null) return ProcessResult(1, 1, '', 'ls: No such file or directory');
    return ProcessResult(1, 0, out, '');
  }
}

ADBService _service(_Runner r) =>
    ADBService(adbPath: 'adb-falso', runner: r.call);

void main() {
  const mediaDir = "-rw-rw---- 1 u0 media_rw 10 2026-01-03 11:01 IMG-20260103-WA0004.jpg\n";

  test('las rutas con espacios viajan como un solo argumento entre comillas', () async {
    final r = _Runner({"ls -lA '$_waImages'": mediaDir});
    final entries = await _service(r).listDir(_waImages);
    expect([for (final e in entries!) e.name], ['IMG-20260103-WA0004.jpg']);
    final shell = r.calls.single;
    expect(shell, ['shell', "ls -lA '$_waImages'"]); // un único argumento
  });

  test('WhatsApp Images y WhatsApp Video (con espacios) se listan como carpetas', () async {
    final r = _Runner({
      "ls -lA '$_wa'":
          'drwxrws--- 2 u0 media_rw 3452 2026-01-01 10:00 WhatsApp Images\n'
          'drwxrws--- 2 u0 media_rw 3452 2026-01-01 10:00 WhatsApp Video\n'
          '-rw-rw---- 1 u0 media_rw 5 2026-01-01 10:00 WhatsApp Audio\n',
      "ls -lA '$_wa/WhatsApp Video'": mediaDir,
    });
    final s = _service(r);
    final top = await s.listDir(_wa);
    expect([for (final e in top!) if (e.isDirectory) e.name],
        ['WhatsApp Images', 'WhatsApp Video']);
    // Un archivo con nombre parecido no cuenta como carpeta.
    expect(top.firstWhere((e) => e.name == 'WhatsApp Audio').isDirectory, isFalse);
    expect((await s.listDir('$_wa/WhatsApp Video'))!.single.name, 'IMG-20260103-WA0004.jpg');
    expect(r.calls.map((c) => c.last), ["ls -lA '$_wa'", "ls -lA '$_wa/WhatsApp Video'"]);
    // Una carpeta que no existe da null, no una lista vacía.
    expect(await s.listDir('$_wa/WhatsApp Stickers'), isNull);
  });

  test('detecta la tarjeta SD por /storage sin ningún ID escrito', () async {
    final r = _Runner({
      "ls -lA '/storage'":
          'drwxrwx--- 18 root media_rw 131072 2026-12-24 19:26 ABCD-1234\n'
          'dr-xr-x--- 6 media_rw media_rw 3452 2025-04-09 12:53 emulated\n'
          'lrwxrwxrwx 1 root root 7 2026-12-23 07:27 sdcard0 -> /sdcard\n'
          'drwxr-xr-x 2 root root 60 2026-12-23 07:29 self\n',
      "ls -lA '/storage/ABCD-1234/DCIM'":
          'drwxrwx--- 2 root media_rw 4096 2026-01-01 10:00 Camera\n',
    });
    final s = _service(r);
    expect(await s.storageVolumes(), ['ABCD-1234']);
  });

  test('estados del móvil: listo, sin autorizar, offline y sin móvil', () async {
    Future<DeviceStatus> status(String out) async =>
        (await _service(_Runner({}, devices: out)).deviceInfo()).status;
    expect(await status('List of devices attached\nXYZ\tdevice product:a model:M1\n'),
        DeviceStatus.ready);
    expect(await status('List of devices attached\nXYZ\tunauthorized\n'),
        DeviceStatus.unauthorized);
    expect(await status('List of devices attached\nXYZ\toffline\n'), DeviceStatus.offline);
    expect(await status('List of devices attached\n\n'), DeviceStatus.noDevice);
  });

  test('con un móvil listo, los comandos siguientes llevan -s <serie>', () async {
    final r = _Runner({"ls -lA '/x'": mediaDir},
        devices: 'List of devices attached\nSER1\tdevice model:Foo\n');
    final s = _service(r);
    final info = await s.deviceInfo();
    expect(info.model, 'Foo');
    await s.listDir('/x');
    expect(r.calls.last, ['-s', 'SER1', 'shell', "ls -lA '/x'"]);
  });

  test('si ls falla, la carpeta se considera inexistente (null), no vacía', () async {
    expect(await _service(_Runner({})).listDir('/no/existe'), isNull);
  });

  test('muestra el nombre comercial del móvil y lo pregunta una sola vez', () async {
    final r = _Runner({'ro.product.marketname': 'Móvil de ejemplo 5G\r\n'},
        devices: 'List of devices attached\nSER1\tdevice model:AB12CD\n');
    final s = _service(r);
    final a = await s.deviceInfo();
    expect(a.marketName, 'Móvil de ejemplo 5G');
    expect(a.displayName, 'Móvil de ejemplo 5G');
    expect(a.model, 'AB12CD');
    await s.deviceInfo();
    expect(r.calls.where((c) => c.contains('getprop')).length, 1);
  });

  test('sin nombre comercial se enseña el código del modelo', () async {
    final r = _Runner({}, devices: 'List of devices attached\nSER1\tdevice model:AB12CD\n');
    final info = await _service(r).deviceInfo();
    expect(info.marketName, isNull);
    expect(info.displayName, 'AB12CD');
  });
}
