import 'package:photo_organizer_pc/core/copy/copy_controller.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/features/organizer/data/repositories/organizer_repository.dart';
import 'package:photo_organizer_pc/features/organizer/domain/models/file_item.dart';
import 'package:photo_organizer_pc/features/organizer/domain/models/transfer_progress.dart';

/// Pantalla principal actual. Toda la copia la hace [CopyController]; aquí
/// solo quedan el árbol de carpetas, scrcpy y los atajos que usa la interfaz.
class OrganizerViewModel extends CopyController {
  final OrganizerRepository repository;

  List<FileItem> tree = [];
  bool isTreeLoading = false;

  OrganizerViewModel({
    required this.repository,
    super.service,
    super.settings,
    super.guard,
    super.pickFolder,
    super.freeSpace,
  }) : super(adb: repository.adbService);

  // ---- nombres que usa la interfaz actual ----
  bool get isActionLoading => isBusy;
  bool get isAnyLoading => isTreeLoading || isBusy;
  List<String> get operationLogs => logs;
  String? get destinationFolder => destination;

  TransferProgress? get currentProgress {
    final p = progress;
    if (p == null) return null;
    return TransferProgress(
      current: p.index,
      total: p.total,
      currentFile: p.fileName,
      type: TransferType.pull,
      filePercentage: p.fileTotal <= 0 ? null : p.fileBytes / p.fileTotal * 100,
    );
  }

  String get statusSummary {
    final c = isDeviceConnected;
    if (c == null) return 'Estado: sin comprobar';
    if (!c) return 'Estado: ${CopyController.deviceMessage(device!.status)}';
    if (isAnyLoading) return 'Estado: trabajando';
    return 'Estado: móvil conectado${device?.model == null ? '' : ' (${device!.model})'}';
  }

  // ---- conexión y árbol ----
  Future<void> checkConnection() async {
    isTreeLoading = true;
    clearMessages();
    notifyListeners();
    try {
      await refreshDevice();
      if (device!.isReady) {
        successMessage = 'Móvil conectado.';
        tree = await repository.buildRootTree();
      } else {
        tree = [];
        errorMessage = CopyController.deviceMessage(device!.status);
      }
    } catch (e) {
      errorMessage = 'No se pudo leer el móvil.';
      errorDetail = '$e';
    } finally {
      isTreeLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadSubdirectories(FileItem item) async {
    isTreeLoading = true;
    notifyListeners();
    try {
      item.children.addAll(await repository.loadDirectories(item.path));
    } finally {
      isTreeLoading = false;
      notifyListeners();
    }
  }

  Future<void> startScrcpy() async {
    try {
      await repository.startScrcpy();
      successMessage = 'Ventana del móvil abierta.';
    } catch (e) {
      errorMessage = 'No se pudo abrir la pantalla del móvil.';
      errorDetail = '$e';
    }
    notifyListeners();
  }

  // ---- atajos: Cámara en la SD ----
  Future<void> _camera(DateFilter f, VolumeScope v, String name) => start(
      CopyRequest(sources: {MediaSourceKind.camera}, dateFilter: f, volume: v),
      operation: name);

  Future<void> extractTodayMedia() =>
      _camera(DateFilter.today(), VolumeScope.sd, 'Copiando lo de hoy (SD)');
  Future<void> copyAndOrganizeMedia({required int year}) =>
      _camera(DateFilter.year(year), VolumeScope.sd, 'Copiando $year (SD)');
  Future<void> extractSpecificDateMedia(DateTime? d) => d == null
      ? Future.sync(() {
          errorMessage = 'Elige una fecha.';
          notifyListeners();
        })
      : _camera(DateFilter.day(d.year, d.month, d.day), VolumeScope.sd, 'Copiando un día (SD)');
  Future<void> copyMediaByMonth(int year, int month) =>
      _camera(DateFilter.month(year, month), VolumeScope.sd, 'Copiando un mes (SD)');

  // ---- atajos: Cámara en la memoria interna ----
  Future<void> copyFromInternalStorage({required int year}) =>
      _camera(DateFilter.year(year), VolumeScope.internal, 'Copiando $year (interno)');
  Future<void> copyFromInternalStorageByMonth(int year, int month) =>
      _camera(DateFilter.month(year, month), VolumeScope.internal, 'Copiando un mes (interno)');
  Future<void> extractTodayMediaFromInternal() =>
      _camera(DateFilter.today(), VolumeScope.internal, 'Copiando lo de hoy (interno)');
  Future<void> extractSpecificDateFromInternal(DateTime? d) => d == null
      ? Future.sync(() {
          errorMessage = 'Elige una fecha.';
          notifyListeners();
        })
      : _camera(DateFilter.day(d.year, d.month, d.day), VolumeScope.internal, 'Copiando un día (interno)');

  // ---- atajos: Capturas ----
  Future<void> _shots(DateFilter f, String name) => start(
      CopyRequest(sources: {MediaSourceKind.screenshots}, dateFilter: f, volume: VolumeScope.internal),
      operation: name);
  Future<void> copyScreenshotsByYear({required int year}) =>
      _shots(DateFilter.year(year), 'Copiando capturas de $year');
  Future<void> copyScreenshotsByMonth({required int year, required int month}) =>
      _shots(DateFilter.month(year, month), 'Copiando capturas de un mes');
  Future<void> copyScreenshotsByDate(DateTime? d) => d == null
      ? Future.sync(() {
          errorMessage = 'Elige una fecha.';
          notifyListeners();
        })
      : _shots(DateFilter.day(d.year, d.month, d.day), 'Copiando capturas de un día');
}
