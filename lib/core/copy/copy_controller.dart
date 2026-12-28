import 'dart:async';

import 'package:flutter/foundation.dart';

import '../adb/adb_client.dart';
import '../settings/destination_guard.dart';
import '../settings/folder_picker.dart';
import '../settings/settings_store.dart';
import 'copy_models.dart';
import 'copy_service.dart';
import 'format.dart' as fmt;
import 'format.dart' show remainingText;
import 'free_space.dart';

/// Estado y flujo completo de una copia: móvil → escanear → destino → espacio
/// → copiar → informe. Lo comparten todas las pantallas.
class CopyController extends ChangeNotifier {
  final AdbClient adb;
  final CopyService service;
  final SettingsStore settings;
  final DestinationGuard guard;
  final FolderPicker pickFolder;
  final FreeSpaceProvider freeSpace;

  CopyController({
    required this.adb,
    CopyService? service,
    SettingsStore? settings,
    DestinationGuard? guard,
    FolderPicker? pickFolder,
    FreeSpaceProvider? freeSpace,
  })  : service = service ?? CopyService(adb),
        settings = settings ?? SettingsStore(),
        guard = guard ?? DestinationGuard(),
        pickFolder = pickFolder ?? systemFolderPicker,
        freeSpace = freeSpace ?? systemFreeSpace;

  DeviceInfo? device;
  String? destination;
  CopyPlan? plan;
  CopyReport? report;
  CopyProgress? progress;
  String? currentOperation;
  bool isBusy = false;
  bool isScanning = false;

  /// Mensaje corto en español normal y, aparte, el detalle técnico.
  String? errorMessage;
  String? errorDetail;
  String? successMessage;
  final List<String> logs = [];

  CancelToken? _cancel;
  final Stopwatch _clock = Stopwatch();
  /// Bytes que de verdad hay que copiar (sin lo que ya estaba en el destino).
  @visibleForTesting
  int toCopyBytes = 0;
  Completer<void>? _running;

  /// Se ha pulsado «Cancelar» y se está terminando el archivo en curso.
  bool isCancelling = false;

  /// Solo para pruebas: tiempo transcurrido simulado.
  @visibleForTesting
  Duration? fakeElapsed;

  Duration get elapsed => fakeElapsed ?? _clock.elapsed;

  /// Texto del tiempo restante, o `null` si todavía no se puede estimar
  /// (primeros segundos, o casi todo ya estaba copiado).
  String? get remainingEstimate {
    final pr = progress;
    if (pr == null || !isBusy) return null;
    final realDone = pr.bytesDone - pr.skippedBytes;
    final left = toCopyBytes - realDone;
    // La velocidad se mide desde la última vez que se saltó un archivo, para
    // que los archivos ya copiados (que pasan al instante) no la falseen.
    final seconds = (elapsed - _realSince).inMilliseconds / 1000;
    final bytes = realDone - _realBase;
    if (seconds < 2 || bytes < 1024 * 1024) return null;
    if (left <= 0) return 'menos de un minuto';
    final rate = bytes / seconds;
    if (rate <= 0) return null;
    return remainingText(Duration(seconds: (left / rate).round()));
  }

  Duration _realSince = Duration.zero;
  int _realBase = 0;
  int _lastSkippedBytes = 0;

  void _trackProgress(CopyProgress pr) {
    if (pr.skippedBytes != _lastSkippedBytes) {
      _lastSkippedBytes = pr.skippedBytes;
      _realSince = elapsed;
      _realBase = pr.bytesDone - pr.skippedBytes;
    }
  }

  // ----------------------------------------------------------------- móvil

  Future<void> init() async {
    destination = await settings.loadDestination();
    await refreshDevice();
  }

  Future<void> refreshDevice() async {
    device = await adb.deviceInfo();
    notifyListeners();
  }

  static String deviceMessage(DeviceStatus s) {
    switch (s) {
      case DeviceStatus.ready:
        return 'Móvil conectado.';
      case DeviceStatus.noDevice:
        return 'No se detecta el móvil. Conéctalo por USB, desbloquéalo y '
            'activa la depuración USB.';
      case DeviceStatus.unauthorized:
        return 'El móvil no está autorizado. Mira su pantalla y pulsa '
            '«Permitir depuración USB».';
      case DeviceStatus.offline:
        return 'El móvil aparece sin conexión. Desenchufa el cable, vuelve '
            'a enchufarlo y desbloquea el móvil.';
      case DeviceStatus.adbMissing:
        return 'No se encuentra adb. Reinstala la app o copia la carpeta tools/adb.';
    }
  }

  // --------------------------------------------------------------- destino

  /// Abre el selector del sistema, valida y recuerda la carpeta.
  Future<String?> chooseDestination() async {
    final picked = await pickFolder(initialDirectory: destination);
    if (picked == null) return null;
    final problem = await guard.validate(picked);
    if (problem != null) {
      _error(problem);
      return null;
    }
    destination = picked;
    await settings.saveDestination(picked);
    notifyListeners();
    return picked;
  }

  // ----------------------------------------------------------------- copia

  /// Escanea sin copiar nada: cuántos archivos y cuánto ocupan.
  Future<CopyPlan?> scan(CopyRequest request) async {
    clearMessages();
    isScanning = true;
    notifyListeners();
    try {
      plan = await service.scan(request);
      _log('Encontrados ${plan!.files.length} archivos (${plan!.totalBytes} bytes).');
      return plan;
    } on DeviceNotReady catch (e) {
      device = DeviceInfo(e.status);
      _error(deviceMessage(e.status));
    } catch (e) {
      _error('No se pudo leer el móvil.', '$e');
    } finally {
      isScanning = false;
      notifyListeners();
    }
    return null;
  }

  /// Flujo completo. La primera vez pide la carpeta de destino.
  /// [ready] = un plan ya calculado (de la vista previa); si no, se lee el móvil.
  Future<void> start(CopyRequest request,
      {String operation = 'Copiando', CopyPlan? ready}) async {
    if (isBusy) return;
    clearMessages();
    report = null;
    progress = null;

    var dest = destination;
    if (dest != null) {
      final problem = await guard.validate(dest);
      if (problem != null) {
        dest = null; // la guardada ya no vale: se vuelve a pedir
        _error('La carpeta de destino ya no sirve. $problem');
      }
    }
    final hadProblem = dest == null && destination != null;
    dest ??= await chooseDestination();
    if (dest != null && hadProblem) clearMessages();
    if (dest == null) {
      if (errorMessage == null) _error('Elige una carpeta de destino para poder copiar.');
      notifyListeners();
      return;
    }

    isBusy = true;
    isCancelling = false;
    currentOperation = operation;
    _cancel = CancelToken();
    _running = Completer<void>();
    _clock
      ..reset()
      ..start();
    toCopyBytes = 0;
    notifyListeners();
    try {
      final p = ready ?? await scan(request);
      if (p == null) return;
      if (p.files.isEmpty) {
        successMessage = 'No hay archivos que copiar con esa selección.';
        return;
      }

      final est = await service.estimate(p, dest);
      toCopyBytes = est.toCopyBytes;
      final free = await freeSpace(dest);
      const margin = 100 * 1024 * 1024;
      if (free != null && est.toCopyBytes + margin > free) {
        final missing = est.toCopyBytes + margin - free;
        _error('No hay espacio suficiente en el disco de destino. Faltan '
            'unos ${formatBytes(missing)}. Libera espacio o elige otra carpeta.');
        return;
      }

      _realSince = Duration.zero;
      _realBase = 0;
      _lastSkippedBytes = 0;
      final r = await service.run(p, dest, cancel: _cancel, onProgress: (pr) {
        _trackProgress(pr);
        progress = pr;
        notifyListeners();
      });
      report = r;
      _finish(r);
    } catch (e) {
      _error('La copia se ha detenido por un error inesperado.', '$e');
    } finally {
      isBusy = false;
      isCancelling = false;
      currentOperation = null;
      _cancel = null;
      _clock.stop();
      _running?.complete();
      _running = null;
      notifyListeners();
    }
  }

  void cancel() {
    if (!isBusy || isCancelling) return;
    isCancelling = true;
    _cancel?.cancel();
    notifyListeners();
  }

  /// Para cerrar la ventana: cancela y espera a que el archivo en curso
  /// termine de limpiarse (sin dejar `.part`).
  Future<void> cancelAndWait() async {
    final running = _running;
    if (running == null) return;
    cancel();
    await running.future.timeout(const Duration(seconds: 15), onTimeout: () {});
  }

  /// Quita el resultado de la pantalla.
  void dismissReport() {
    report = null;
    progress = null;
    clearMessages();
    notifyListeners();
  }

  void _finish(CopyReport r) {
    // El resultado se enseña en su propio panel (report); aquí solo queda el
    // registro técnico.
    _log('Copiados ${r.copied}, ya existentes ${r.skipped}, fallidos '
        '${r.failed.length}, pendientes ${r.pending}'
        '${r.cancelled ? ' (cancelada)' : ''}${r.deviceLost ? ' (móvil desconectado)' : ''}'
        '${r.stopReason != null ? ' (${r.stopReason!.name})' : ''}.');
  }

  // ------------------------------------------------------------- mensajes

  void clearMessages() {
    errorMessage = null;
    errorDetail = null;
    successMessage = null;
  }

  void _error(String message, [String? detail]) {
    errorMessage = message;
    errorDetail = detail;
    _log('Error: $message${detail == null ? '' : ' ($detail)'}');
    notifyListeners();
  }

  void _log(String message) {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    logs.add('[${two(n.hour)}:${two(n.minute)}:${two(n.second)}] $message');
    if (logs.length > 200) logs.removeAt(0);
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  static String formatBytes(int bytes) => fmt.formatBytes(bytes);
}
