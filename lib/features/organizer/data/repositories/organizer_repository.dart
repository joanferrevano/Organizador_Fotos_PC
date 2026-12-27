import 'package:photo_organizer_pc/core/adb/adb_service.dart';
import 'package:photo_organizer_pc/core/adb/scrcpy_launcher.dart';
import 'package:photo_organizer_pc/features/organizer/domain/models/file_item.dart';

/// Datos del móvil que no son copias: estado, árbol de carpetas y scrcpy.
/// Las copias las hace `CopyService` (core/copy).
class OrganizerRepository {
  final ADBService adbService;

  OrganizerRepository({required this.adbService});

  Future<bool> checkDeviceConnection() => adbService.isDeviceConnected();

  /// Memoria interna y cada tarjeta SD detectada (sin ningún ID escrito).
  Future<List<FileItem>> buildRootTree() async {
    const internal = '/storage/emulated/0';
    final roots = <FileItem>[
      FileItem(
        name: 'Almacenamiento interno',
        path: internal,
        children: await loadDirectories(internal),
      ),
    ];
    for (final volume in await adbService.storageVolumes()) {
      final path = '/storage/$volume';
      roots.add(FileItem(
        name: 'Tarjeta SD ($volume)',
        path: path,
        children: await loadDirectories(path),
      ));
    }
    return roots;
  }

  Future<List<FileItem>> loadDirectories(String path) async {
    final dirs = await adbService.listDirectories(path);
    return [for (final d in dirs) FileItem(name: d, path: '$path/$d', children: [])];
  }

  Future<void> startScrcpy() async {
    await ScrcpyLauncher.start();
  }
}
