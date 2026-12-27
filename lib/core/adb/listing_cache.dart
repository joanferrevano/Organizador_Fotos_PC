import 'adb_client.dart';

/// Recuerda el contenido de las carpetas del móvil unos instantes, para que
/// cambiar una fecha o marcar otra opción no obligue a volver a leerlo todo.
/// Solo se usa para MIRAR (vista previa); la copia siempre lee de nuevo.
class ListingCache implements AdbClient {
  final AdbClient inner;
  final Duration ttl;
  final DateTime Function() now;
  final Map<String, ({DateTime at, List<RemoteEntry>? entries})> _dirs = {};

  ListingCache(this.inner, {this.ttl = const Duration(minutes: 2), DateTime Function()? now})
      : now = now ?? DateTime.now;

  void invalidate() => _dirs.clear();

  @override
  Future<List<RemoteEntry>?> listDir(String path) async {
    final hit = _dirs[path];
    if (hit != null && now().difference(hit.at) < ttl) return hit.entries;
    final entries = await inner.listDir(path);
    _dirs[path] = (at: now(), entries: entries);
    return entries;
  }

  @override
  Future<DeviceInfo> deviceInfo() => inner.deviceInfo();

  @override
  Future<List<String>> storageVolumes() => inner.storageVolumes();

  @override
  Future<PullResult> pull(String remotePath, String localPath, {CancelToken? cancel}) =>
      inner.pull(remotePath, localPath, cancel: cancel);

  @override
  Future<({int size, DateTime modified})?> remoteStat(String path) =>
      inner.remoteStat(path);
}
