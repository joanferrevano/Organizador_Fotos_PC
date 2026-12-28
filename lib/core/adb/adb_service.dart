import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../copy/safe_copier.dart';
import 'adb_client.dart';
import 'adb_locator.dart';
import 'ls_parser.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
    String executable, List<String> arguments);
typedef ProcessStarter = Future<Process> Function(
    String executable, List<String> arguments);

/// Acceso al móvil por adb. SOLO LECTURA: no existe ninguna función que
/// escriba, mueva, renombre o borre nada en el móvil.
///
/// Reglas que no hay que perder (costaron encontrarlas):
///  * Las rutas con espacios (`WhatsApp Images`, `WhatsApp Video`) viajan
///    como UN solo argumento entre comillas simples (`shellQuote`).
///  * `checkDirectoryExists` mira el listado de la carpeta padre y busca el
///    nombre: `test -d ... && echo` fallaba con esas rutas.
///  * adb se localiza y su servidor se arranca UNA sola vez.
class ADBService implements AdbClient {
  final String? _fixedAdbPath;
  final ProcessRunner _run;
  final ProcessStarter _start;
  String? _serial;
  final Map<String, String?> _marketNames = {};

  static final Map<String, Future<void>> _serverStarted = {};

  ADBService({
    String? adbPath,
    ProcessRunner? runner,
    ProcessStarter? starter,
  })  : _fixedAdbPath = adbPath,
        _run = runner ?? _defaultRun,
        _start = starter ?? _defaultStart;

  static Future<ProcessResult> _defaultRun(String exe, List<String> args) =>
      Process.run(exe, args,
          stdoutEncoding: const Utf8Codec(allowMalformed: true),
          stderrEncoding: const Utf8Codec(allowMalformed: true));

  static Future<Process> _defaultStart(String exe, List<String> args) =>
      Process.start(exe, args);

  // ---------------------------------------------------------------- adb

  Future<String> _adb() async {
    final path = _fixedAdbPath ?? await AdbLocator.find(AdbTool.adb);
    if (path == null) {
      throw const AdbException(
          'No se encuentra adb. Reinstala la app o copia la carpeta tools/adb.');
    }
    if (_fixedAdbPath == null) {
      _serverStarted[path] ??= _run(path, ['start-server']).then((_) {});
      await _serverStarted[path];
    }
    return path;
  }

  List<String> _withSerial(List<String> args) =>
      _serial == null ? args : ['-s', _serial!, ...args];

  Future<ProcessResult> _adbRun(List<String> args) async {
    final adb = await _adb();
    return _run(adb, _withSerial(args));
  }

  Future<ProcessResult> _shell(String command) => _adbRun(['shell', command]);

  // ------------------------------------------------------------ móvil

  @override
  Future<DeviceInfo> deviceInfo() async {
    final String adb;
    try {
      adb = await _adb();
    } on AdbException {
      return const DeviceInfo(DeviceStatus.adbMissing);
    }
    try {
      final r = await _run(adb, ['devices', '-l']);
      final info = _parseDevices(r.stdout.toString());
      if (info.isReady) {
        final name = await _marketName(info.serial!);
        return DeviceInfo(DeviceStatus.ready,
            serial: info.serial, model: info.model, marketName: name);
      }
      return info;
    } catch (_) {
      return const DeviceInfo(DeviceStatus.noDevice);
    }
  }

  /// Nombre comercial del móvil (se pregunta una vez por móvil y se recuerda).
  Future<String?> _marketName(String serial) async {
    if (_marketNames.containsKey(serial)) return _marketNames[serial];
    String? found;
    for (final prop in const [
      'ro.product.marketname',
      'ro.product.vendor.marketname',
      'ro.product.odm.marketname',
      'ro.config.marketing_name',
      'ro.vendor.product.display',
    ]) {
      try {
        final r = await _run(await _adb(), ['-s', serial, 'shell', 'getprop', prop]);
        final v = r.stdout.toString().trim();
        if (r.exitCode == 0 && v.isNotEmpty) {
          found = v;
          break;
        }
      } catch (_) {
        return null; // sin respuesta: se vuelve a intentar en el siguiente sondeo
      }
    }
    _marketNames[serial] = found;
    return found;
  }

  DeviceInfo _parseDevices(String output) {
    DeviceInfo? ready;
    var unauthorized = false;
    var offline = false;
    for (final raw in output.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty ||
          line.startsWith('List of devices') ||
          line.startsWith('*')) {
        continue;
      }
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final serial = parts[0];
      switch (parts[1]) {
        case 'device':
          final model = RegExp(r'model:(\S+)').firstMatch(line)?.group(1);
          ready ??= DeviceInfo(DeviceStatus.ready, serial: serial, model: model);
        case 'unauthorized':
          unauthorized = true;
        case 'offline':
          offline = true;
      }
    }
    if (ready != null) {
      _serial = ready.serial;
      return ready;
    }
    _serial = null;
    if (unauthorized) return const DeviceInfo(DeviceStatus.unauthorized);
    if (offline) return const DeviceInfo(DeviceStatus.offline);
    return const DeviceInfo(DeviceStatus.noDevice);
  }

  Future<bool> isDeviceConnected() async => (await deviceInfo()).isReady;

  // ---------------------------------------------------------- listados

  @override
  Future<List<String>> storageVolumes() async {
    final entries = await listDir('/storage');
    if (entries == null) return [];
    const internal = {'emulated', 'self', 'sdcard0', 'knox-emulated'};
    return [
      for (final e in entries)
        if (e.isDirectory && !internal.contains(e.name)) e.name
    ];
  }

  @override
  Future<List<RemoteEntry>?> listDir(String path) async {
    try {
      final r = await _shell('ls -lA ${shellQuote(path)}');
      if (r.exitCode != 0) return null;
      return parseLsLong(r.stdout.toString());
    } catch (_) {
      return null;
    }
  }

  /// Nombres de las subcarpetas de [directoryPath] (vacío si falla).
  Future<List<String>> listDirectories(String directoryPath) async {
    final entries = await listDir(directoryPath) ?? [];
    return [
      for (final e in entries)
        if (e.isDirectory) e.name
    ];
  }

  /// Nombres de los archivos de [directoryPath] (vacío si falla).
  Future<List<String>> listFiles(String directoryPath) async {
    final entries = await listDir(directoryPath) ?? [];
    return [
      for (final e in entries)
        if (!e.isDirectory) e.name
    ];
  }

  /// Se mira el listado de la carpeta padre y se busca el nombre.
  Future<bool> checkDirectoryExists(String directoryPath) async {
    final trimmed = directoryPath.endsWith('/') && directoryPath.length > 1
        ? directoryPath.substring(0, directoryPath.length - 1)
        : directoryPath;
    final cut = trimmed.lastIndexOf('/');
    if (cut < 0) return false;
    final parent = cut == 0 ? '/' : trimmed.substring(0, cut);
    final name = trimmed.substring(cut + 1);
    if (name.isEmpty) return true;
    final entries = await listDir(parent);
    if (entries == null) return false;
    return entries.any((e) => e.isDirectory && e.name == name);
  }

  /// Primera tarjeta SD que tenga `DCIM/Camera`, sin ningún ID escrito.
  Future<String?> detectSDCameraPath() async {
    for (final volume in await storageVolumes()) {
      final path = '/storage/$volume/DCIM/Camera';
      if (await checkDirectoryExists(path)) return path;
    }
    return null;
  }

  // ----------------------------------------------------------- copia

  @override
  Future<({int size, DateTime modified})?> remoteStat(String path) async {
    try {
      final r = await _shell("stat -c '%s %Y' ${shellQuote(path)}");
      if (r.exitCode != 0) return null;
      final m = RegExp(r'^(\d+)\s+(\d+)\s*$')
          .firstMatch(r.stdout.toString().trim());
      if (m == null) return null;
      return (
        size: int.parse(m.group(1)!),
        modified: DateTime.fromMillisecondsSinceEpoch(
            int.parse(m.group(2)!) * 1000),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<PullResult> pull(String remotePath, String localPath,
      {CancelToken? cancel}) async {
    if (cancel?.isCancelled ?? false) {
      return const PullResult(ok: false, cancelled: true);
    }
    final adb = await _adb();
    final proc = await _start(adb, _withSerial(['pull', '-a', remotePath, localPath]));
    cancel?.onCancel(() => proc.kill());

    final out = proc.stdout.transform(const Utf8Decoder(allowMalformed: true)).join();
    final err = proc.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    final code = await proc.exitCode;
    final stderr = (await err).trim();
    final stdout = (await out).trim();

    if (cancel?.isCancelled ?? false) {
      return const PullResult(ok: false, cancelled: true);
    }
    if (code != 0) {
      return PullResult(ok: false, error: stderr.isNotEmpty ? stderr : stdout);
    }
    return const PullResult(ok: true);
  }

  /// Copia un archivo con [SafeCopier] (temporal, tamaño, sin sobrescribir).
  /// Devuelve la ruta final; lanza [AdbException] si falla.
  Future<String> pullFile(String remotePath, String localPath,
      {bool preserveMetadata = true}) async {
    final stat = await remoteStat(remotePath);
    if (stat == null) {
      throw AdbException('El archivo ya no está en el móvil.', remotePath);
    }
    final outcome = await SafeCopier(this).copyFile(
      remotePath: remotePath,
      remoteSize: stat.size,
      remoteModified: stat.modified,
      destDir: p.dirname(localPath),
      name: p.basename(localPath),
    );
    switch (outcome.kind) {
      case CopyKind.copied:
      case CopyKind.skipped:
        return outcome.path!;
      case CopyKind.failed:
      case CopyKind.cancelled:
        throw AdbException(outcome.message ?? 'No se pudo copiar.', outcome.detail);
    }
  }
}
