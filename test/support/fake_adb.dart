import 'dart:io';

import 'package:photo_organizer_pc/core/adb/adb_client.dart';

/// Móvil simulado para los tests: sin adb y sin móvil real.
class FakeAdb implements AdbClient {
  DeviceInfo device = const DeviceInfo(DeviceStatus.ready, serial: 'FAKE', model: 'Fake');

  /// Carpeta del móvil -> entradas. Si no está, la carpeta "no existe".
  final Map<String, List<RemoteEntry>> dirs = {};

  /// Ruta del móvil -> contenido del archivo.
  final Map<String, List<int>> contents = {};

  List<String> volumes = [];
  final List<String> pulled = [];

  /// Se ejecuta al empezar cada pull (para cancelar o desenchufar a mitad).
  Future<void> Function(String remotePath)? onPullStart;
  PullResult? forcedResult;

  /// Si es true, escribe solo la mitad del archivo (copia a medias).
  bool truncate = false;

  @override
  Future<DeviceInfo> deviceInfo() async => device;

  @override
  Future<List<String>> storageVolumes() async => volumes;

  /// Si no es null, listDir espera a que termine (para ver el estado «analizando»).
  Future<void>? listGate;
  int listCalls = 0;
  final List<String> listed = [];

  @override
  Future<List<RemoteEntry>?> listDir(String path) async {
    listCalls++;
    listed.add(path);
    if (listGate != null) await listGate;
    return dirs[path];
  }

  @override
  Future<({int size, DateTime modified})?> remoteStat(String path) async {
    final c = contents[path];
    if (c == null) return null;
    return (size: c.length, modified: DateTime(2026, 2, 21, 2, 46));
  }

  @override
  Future<PullResult> pull(String remotePath, String localPath,
      {CancelToken? cancel}) async {
    pulled.add(remotePath);
    if (onPullStart != null) await onPullStart!(remotePath);
    if (cancel?.isCancelled ?? false) {
      return const PullResult(ok: false, cancelled: true);
    }
    if (forcedResult != null) return forcedResult!;
    final data = contents[remotePath];
    if (data == null) {
      return const PullResult(
          ok: false, error: "adb: error: failed to stat remote object: No such file or directory");
    }
    final bytes = truncate ? data.sublist(0, data.length ~/ 2) : data;
    await File(localPath).writeAsBytes(bytes);
    return const PullResult(ok: true);
  }

  /// Atajo: añade un archivo al móvil simulado.
  void addFile(String dir, String name, List<int> data, {DateTime? modified}) {
    contents['$dir/$name'] = data;
    (dirs[dir] ??= []).add(RemoteEntry(
        name: name,
        isDirectory: false,
        size: data.length,
        modified: modified ?? DateTime(2026, 2, 21, 2, 46)));
  }
}
