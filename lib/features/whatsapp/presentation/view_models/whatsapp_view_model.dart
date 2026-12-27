import 'package:photo_organizer_pc/core/adb/adb_service.dart';
import 'package:photo_organizer_pc/core/copy/copy_controller.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';
import 'package:photo_organizer_pc/features/organizer/domain/models/transfer_progress.dart';

/// Pantalla de WhatsApp actual. Copia las RECIBIDAS (incluida Private); las
/// enviadas y el resto de opciones llegarán con la interfaz nueva.
class WhatsAppViewModel extends CopyController {
  WhatsAppViewModel({
    required ADBService adbService,
    super.service,
    super.settings,
    super.guard,
    super.pickFolder,
    super.freeSpace,
  }) : super(adb: adbService);

  bool get isLoading => isBusy;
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

  Future<void> checkConnection() => refreshDevice().then((_) {
        if (device!.isReady) {
          successMessage = 'Móvil conectado.';
        } else {
          errorMessage = CopyController.deviceMessage(device!.status);
        }
        notifyListeners();
      });

  Future<void> _wa(DateFilter f, MediaTypeFilter type, String name) => start(
      CopyRequest(
          sources: {MediaSourceKind.whatsappReceived}, dateFilter: f, type: type),
      operation: name);

  Future<void> copyWhatsAppImagesByYear({required int year}) =>
      _wa(DateFilter.year(year), MediaTypeFilter.images, 'Copiando imágenes de WhatsApp de $year');
  Future<void> copyWhatsAppImagesByMonth(int year, int month) =>
      _wa(DateFilter.month(year, month), MediaTypeFilter.images, 'Copiando imágenes de WhatsApp de un mes');
  Future<void> copyWhatsAppImagesByDate(DateTime d) =>
      _wa(DateFilter.day(d.year, d.month, d.day), MediaTypeFilter.images, 'Copiando imágenes de WhatsApp de un día');
  Future<void> copyWhatsAppVideosByYear({required int year}) =>
      _wa(DateFilter.year(year), MediaTypeFilter.videos, 'Copiando vídeos de WhatsApp de $year');
  Future<void> copyWhatsAppVideosByMonth(int year, int month) =>
      _wa(DateFilter.month(year, month), MediaTypeFilter.videos, 'Copiando vídeos de WhatsApp de un mes');
  Future<void> copyWhatsAppVideosByDate(DateTime d) =>
      _wa(DateFilter.day(d.year, d.month, d.day), MediaTypeFilter.videos, 'Copiando vídeos de WhatsApp de un día');
}
