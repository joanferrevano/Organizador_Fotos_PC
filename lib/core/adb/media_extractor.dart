import 'dart:io';

import 'package:path/path.dart' as path;

import '../media/media_date.dart';
import '../media/media_selector.dart';
import '../adb/adb_service.dart';
import 'package:photo_organizer_pc/features/organizer/domain/models/transfer_progress.dart';

/// Copia desde la SD usando el lector único de fechas.
class MediaExtractorService {
  final ADBService adbService = ADBService();

  /// Extraer archivos de hoy desde la SD
  Future<void> extractTodayMedia({
    Function(TransferProgress)? onProgress,
    String? customLocalPath,
  }) =>
      extractMedia(DateFilter.today(),
          customLocalPath: customLocalPath, onProgress: onProgress);

  /// Extraer archivos de una fecha específica
  Future<void> extractMediaFromDate(
    DateTime date, {
    String? customLocalPath,
    bool preserveMetadata = true,
    Function(TransferProgress)? onProgress,
  }) =>
      extractMedia(DateFilter.day(date.year, date.month, date.day),
          customLocalPath: customLocalPath, onProgress: onProgress);

  /// Extraer archivos de un mes específico
  Future<void> extractMediaFromMonth(
    int year,
    int month, {
    String? customLocalPath,
    bool preserveMetadata = true,
    Function(TransferProgress)? onProgress,
  }) =>
      extractMedia(DateFilter.month(year, month),
          customLocalPath: customLocalPath, onProgress: onProgress);

  Future<void> extractMedia(
    DateFilter filter, {
    String? customLocalPath,
    Function(TransferProgress)? onProgress,
  }) async {
    if (!await adbService.isDeviceConnected()) {
      throw Exception('No hay dispositivo conectado');
    }
    final remoteDir = await adbService.detectSDCameraPath();
    if (remoteDir == null) {
      throw Exception('No se encontró la carpeta DCIM/Camera en la tarjeta SD');
    }
    if (customLocalPath == null) {
      throw Exception('Falta la carpeta de destino');
    }
    final localDir = Directory(customLocalPath);
    await localDir.create(recursive: true);

    final entries = await adbService.listDir(remoteDir) ?? [];
    if (entries.isEmpty) throw Exception('No hay archivos en la carpeta remota');
    final selected = MediaSelector.names(entries, filter);

    for (int i = 0; i < selected.length; i++) {
      final filename = selected[i];
      final remotePath = '$remoteDir/$filename';
      final localPath = path.join(localDir.path, filename);
      onProgress?.call(TransferProgress(
        current: i + 1,
        total: selected.length,
        currentFile: filename,
        type: TransferType.pull,
        sourcePath: remotePath,
        destinationPath: localPath,
      ));
      await adbService.pullFile(remotePath, localPath);
    }
  }
}
