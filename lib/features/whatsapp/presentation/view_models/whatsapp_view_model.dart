import 'dart:io';
import 'package:flutter/material.dart';
import 'package:photo_organizer_pc/core/adb/adb_service.dart';
import 'package:photo_organizer_pc/features/organizer/domain/models/transfer_progress.dart';
import 'package:path/path.dart' as path;
import 'package:photo_organizer_pc/core/copy/month_organizer.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/core/media/media_selector.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';

class WhatsAppViewModel extends ChangeNotifier {
  final ADBService adbService;

  bool? isDeviceConnected;
  String? errorMessage;
  String? successMessage;
  bool isLoading = false;

  TransferProgress? currentProgress;
  String? currentOperation;
  List<String> operationLogs = [];
  String? destinationFolder;

  // Rutas fijas de WhatsApp
  static const String _whatsAppImagesPath =
      '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images';

  static const String _whatsAppVideosPath =
      '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video';

  // Meses en español
  static const Map<int, String> _months = {
    1: 'Enero', 2: 'Febrero', 3: 'Marzo', 4: 'Abril',
    5: 'Mayo', 6: 'Junio', 7: 'Julio', 8: 'Agosto',
    9: 'Septiembre', 10: 'Octubre', 11: 'Noviembre', 12: 'Diciembre',
  };

  WhatsAppViewModel({required this.adbService});

  // ============ CONEXIÓN ============
  Future<void> checkConnection() async {
    _setLoading(true);
    errorMessage = null;

    try {
      _addLog('🔌 Verificando conexión con dispositivo...');
      final connected = await adbService.isDeviceConnected();
      isDeviceConnected = connected;

      if (connected) {
        successMessage = '✅ Dispositivo conectado';
        _addLog('✅ Dispositivo conectado');
        await _checkWhatsAppFolders();
      } else {
        errorMessage = '❌ No hay dispositivo conectado';
        _addLog('❌ Dispositivo no conectado');
      }
    } catch (e) {
      errorMessage = '❌ Error de conexión: $e';
      _addLog('❌ Error: $e');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _checkWhatsAppFolders() async {
    try {
      final imagesExist = await adbService.checkDirectoryExists(_whatsAppImagesPath);
      final videosExist = await adbService.checkDirectoryExists(_whatsAppVideosPath);

      if (imagesExist) _addLog('📸 Carpeta WhatsApp Images encontrada');
      if (videosExist) _addLog('🎥 Carpeta WhatsApp Video encontrada');

      if (!imagesExist && !videosExist) {
        _addLog('⚠️ No se encontraron carpetas de WhatsApp');
      }
    } catch (e) {
      _addLog('⚠️ Error verificando carpetas: $e');
    }
  }

  // ============ MÉTODO EJECUTOR ============
  Future<void> _executeOperation({
    required String operationName,
    required Future<void> Function() operation,
    required String successMessage,
    required String errorPrefix,
    String? folderName,
  }) async {
    if (isDeviceConnected != true) {
      _showError('❌ No hay dispositivo conectado');
      return;
    }

    _setLoading(true);
    currentOperation = operationName;
    currentProgress = null;

    if (folderName != null) {
      destinationFolder = await _createLocalBackupDir(folderName);
      _addLog('📁 Carpeta destino: $destinationFolder');
    }

    _addLog('🔄 INICIANDO: $operationName');

    try {
      await operation();
      _showSuccess(successMessage);
    } catch (e) {
      _showError('$errorPrefix: $e');
    } finally {
      _setLoading(false);
      currentOperation = null;
    }
  }

  // ============ COPIAR IMÁGENES ============
  Future<void> copyWhatsAppImagesByYear({required int year}) async {
    final folderName = 'WhatsApp_Imagenes_$year';

    await _executeOperation(
      operationName: 'Copiando imágenes WhatsApp del año $year',
      operation: () => _copyMediaByYear(
        sourcePath: _whatsAppImagesPath,
        year: year,
        type: MediaTypeFilter.images,
        mediaType: 'imágenes',
      ),
      successMessage: '✅ Imágenes WhatsApp del año $year copiadas',
      errorPrefix: '❌ Error copiando imágenes',
      folderName: folderName,
    );
  }

  Future<void> copyWhatsAppImagesByMonth(int year, int month) async {
    final monthName = _months[month] ?? 'Mes $month';
    final monthStr = month.toString().padLeft(2, '0');
    final folderName = 'WhatsApp_Imagenes_${year}-${monthStr}-$monthName';

    await _executeOperation(
      operationName: 'Copiando imágenes WhatsApp de $monthName $year',
      operation: () => _copyMediaByMonth(
        sourcePath: _whatsAppImagesPath,
        year: year,
        month: month,
        type: MediaTypeFilter.images,
        mediaType: 'imágenes',
      ),
      successMessage: '✅ Imágenes WhatsApp de $monthName $year copiadas',
      errorPrefix: '❌ Error copiando imágenes',
      folderName: folderName,
    );
  }

  Future<void> copyWhatsAppImagesByDate(DateTime date) async {
    final dateStr = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final folderName = 'WhatsApp_Imagenes_$dateStr';

    await _executeOperation(
      operationName: 'Copiando imágenes WhatsApp de $dateStr',
      operation: () => _copyMediaByDate(
        sourcePath: _whatsAppImagesPath,
        date: date,
        type: MediaTypeFilter.images,
        mediaType: 'imágenes',
      ),
      successMessage: '✅ Imágenes WhatsApp de $dateStr copiadas',
      errorPrefix: '❌ Error copiando imágenes',
      folderName: folderName,
    );
  }

  // ============ COPIAR VÍDEOS ============
  Future<void> copyWhatsAppVideosByYear({required int year}) async {
    final folderName = 'WhatsApp_Videos_$year';

    await _executeOperation(
      operationName: 'Copiando vídeos WhatsApp del año $year',
      operation: () => _copyMediaByYear(
        sourcePath: _whatsAppVideosPath,
        year: year,
        type: MediaTypeFilter.videos,
        mediaType: 'vídeos',
      ),
      successMessage: '✅ Vídeos WhatsApp del año $year copiados',
      errorPrefix: '❌ Error copiando vídeos',
      folderName: folderName,
    );
  }

  Future<void> copyWhatsAppVideosByMonth(int year, int month) async {
    final monthName = _months[month] ?? 'Mes $month';
    final monthStr = month.toString().padLeft(2, '0');
    final folderName = 'WhatsApp_Videos_${year}-${monthStr}-$monthName';

    await _executeOperation(
      operationName: 'Copiando vídeos WhatsApp de $monthName $year',
      operation: () => _copyMediaByMonth(
        sourcePath: _whatsAppVideosPath,
        year: year,
        month: month,
        type: MediaTypeFilter.videos,
        mediaType: 'vídeos',
      ),
      successMessage: '✅ Vídeos WhatsApp de $monthName $year copiados',
      errorPrefix: '❌ Error copiando vídeos',
      folderName: folderName,
    );
  }

  Future<void> copyWhatsAppVideosByDate(DateTime date) async {
    final dateStr = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final folderName = 'WhatsApp_Videos_$dateStr';

    await _executeOperation(
      operationName: 'Copiando vídeos WhatsApp de $dateStr',
      operation: () => _copyMediaByDate(
        sourcePath: _whatsAppVideosPath,
        date: date,
        type: MediaTypeFilter.videos,
        mediaType: 'vídeos',
      ),
      successMessage: '✅ Vídeos WhatsApp de $dateStr copiados',
      errorPrefix: '❌ Error copiando vídeos',
      folderName: folderName,
    );
  }

  // ============ MÉTODOS DE COPIA ============
  Future<void> _copyMediaByYear({
    required String sourcePath,
    required int year,
    required MediaTypeFilter type,
    required String mediaType,
  }) async {
    final dirExists = await adbService.checkDirectoryExists(sourcePath);
    if (!dirExists) {
      throw Exception('No se encontró la carpeta de $mediaType');
    }

    final files = await adbService.listDir(sourcePath) ?? [];
    if (files.isEmpty) {
      throw Exception('No hay archivos en la carpeta de $mediaType');
    }

    final filteredFiles = MediaSelector.names(files, DateFilter.year(year), type: type);
    if (filteredFiles.isEmpty) {
      throw Exception('No se encontraron $mediaType del año $year');
    }

    _addLog('📊 Encontrados ${filteredFiles.length} $mediaType del año $year');
    await _copyFiles(filteredFiles, sourcePath, mediaType);

    if (destinationFolder != null) {
      await _organizeByMonth(destinationFolder!);
    }
  }

  Future<void> _copyMediaByMonth({
    required String sourcePath,
    required int year,
    required int month,
    required MediaTypeFilter type,
    required String mediaType,
  }) async {
    final dirExists = await adbService.checkDirectoryExists(sourcePath);
    if (!dirExists) {
      throw Exception('No se encontró la carpeta de $mediaType');
    }

    final files = await adbService.listDir(sourcePath) ?? [];
    if (files.isEmpty) {
      throw Exception('No hay archivos en la carpeta de $mediaType');
    }

    final filteredFiles = MediaSelector.names(files, DateFilter.month(year, month), type: type);
    if (filteredFiles.isEmpty) {
      throw Exception('No se encontraron $mediaType de ${_months[month]} $year');
    }

    _addLog('📊 Encontrados ${filteredFiles.length} $mediaType de ${_months[month]} $year');
    await _copyFiles(filteredFiles, sourcePath, mediaType);
  }

  Future<void> _copyMediaByDate({
    required String sourcePath,
    required DateTime date,
    required MediaTypeFilter type,
    required String mediaType,
  }) async {
    final dirExists = await adbService.checkDirectoryExists(sourcePath);
    if (!dirExists) {
      throw Exception('No se encontró la carpeta de $mediaType');
    }

    final files = await adbService.listDir(sourcePath) ?? [];
    if (files.isEmpty) {
      throw Exception('No hay archivos en la carpeta de $mediaType');
    }

    final filteredFiles = MediaSelector.names(files, DateFilter.day(date.year, date.month, date.day), type: type);
    if (filteredFiles.isEmpty) {
      throw Exception('No se encontraron $mediaType para la fecha especificada');
    }

    _addLog('📊 Encontrados ${filteredFiles.length} $mediaType para la fecha');
    await _copyFiles(filteredFiles, sourcePath, mediaType);
  }

  // ============ COPIA DE ARCHIVOS ============
  Future<void> _copyFiles(
      List<String> files,
      String sourceDir,
      String mediaType,
      ) async {
    if (destinationFolder == null) return;

    for (int i = 0; i < files.length; i++) {
      final file = files[i];
      final remotePath = '$sourceDir/$file';
      final localPath = path.join(destinationFolder!, file);

      currentProgress = TransferProgress(
        current: i + 1,
        total: files.length,
        currentFile: file,
        type: TransferType.pull,
        sourcePath: remotePath,
        destinationPath: localPath,
      );
      notifyListeners();

      _addLog('📥 ${i + 1}/${files.length}: $file');

      try {
        await adbService.pullFile(remotePath, localPath);
      } catch (e) {
        _addLog('⚠️ Error con $file: $e');
      }

      await Future.delayed(const Duration(milliseconds: 50));
    }

    _addLog('✅ Copia completada: ${files.length} $mediaType');
    currentProgress = null;
    notifyListeners();
  }

  Future<void> _organizeByMonth(String sourceDir) async {
    try {
      final moved = await MonthOrganizer.organize(sourceDir);
      _addLog('✅ Organizados $moved archivos por año y mes');
    } catch (e) {
      _addLog('⚠️ Error organizando archivos: $e');
    }
  }

  // ============ UTILIDADES ============
  Future<String> _createLocalBackupDir(String folderName) async {
    try {
      final currentDir = Directory.current;
      final targetDir = Directory(path.join(currentDir.path, folderName));
      await targetDir.create(recursive: true);
      return targetDir.path;
    } catch (e) {
      final homeDir = Platform.environment['HOME'] ?? '';
      final fallbackDir = Directory(path.join(homeDir, 'WhatsApp', folderName));
      await fallbackDir.create(recursive: true);
      return fallbackDir.path;
    }
  }

  // ============ LOGS ============
  void _addLog(String message) {
    final now = DateTime.now();
    final timestamp = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    operationLogs.add('[$timestamp] $message');
    if (operationLogs.length > 100) operationLogs.removeAt(0);
    notifyListeners();
  }

  void _showSuccess(String message) {
    successMessage = message;
    _addLog('✅ $message');
    _clearMessageAfterDelay(message, true);
    notifyListeners();
  }

  void _showError(String message) {
    errorMessage = message;
    _addLog('❌ $message');
    _clearMessageAfterDelay(message, false);
    notifyListeners();
  }

  void _clearMessageAfterDelay(String message, bool isSuccess) {
    Future.delayed(Duration(seconds: isSuccess ? 3 : 5), () {
      if (isSuccess && successMessage == message) successMessage = null;
      if (!isSuccess && errorMessage == message) errorMessage = null;
      notifyListeners();
    });
  }

  void _setLoading(bool loading) {
    isLoading = loading;
    notifyListeners();
  }

  void clearMessages() {
    errorMessage = null;
    successMessage = null;
    notifyListeners();
  }

  void clearLogs() {
    operationLogs.clear();
    _addLog('🗑️ Registro limpiado');
    notifyListeners();
  }
}