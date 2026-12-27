import 'package:flutter/foundation.dart';

import '../adb/adb_client.dart';
import '../settings/destination_guard.dart';
import '../settings/folder_picker.dart';
import '../settings/settings_store.dart';
import 'copy_models.dart';
import 'copy_service.dart';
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

  bool? get isDeviceConnected => device?.isReady;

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
  Future<void> start(CopyRequest request, {String operation = 'Copiando'}) async {
    if (isBusy) return;
    clearMessages();
    report = null;
    progress = null;

    var dest = destination;
    if (dest != null) {
      final problem = await guard.validate(dest);
      if (problem != null) {
        dest = null; // la guardada ya no vale: se vuelve a pedir
      }
    }
    dest ??= await chooseDestination();
    if (dest == null) {
      if (errorMessage == null) _error('Elige una carpeta de destino para poder copiar.');
      notifyListeners();
      return;
    }

    isBusy = true;
    currentOperation = operation;
    _cancel = CancelToken();
    notifyListeners();
    try {
      final p = await scan(request);
      if (p == null) return;
      if (p.files.isEmpty) {
        successMessage = 'No hay archivos que copiar con esa selección.';
        return;
      }

      final est = await service.estimate(p, dest);
      final free = await freeSpace(dest);
      const margin = 100 * 1024 * 1024;
      if (free != null && est.toCopyBytes + margin > free) {
        final missing = est.toCopyBytes + margin - free;
        _error('No hay espacio suficiente en el disco de destino. Faltan '
            'unos ${formatBytes(missing)}. Libera espacio o elige otra carpeta.');
        return;
      }

      final r = await service.run(p, dest, cancel: _cancel, onProgress: (pr) {
        progress = pr;
        notifyListeners();
      });
      report = r;
      _finish(r);
    } catch (e) {
      _error('La copia se ha detenido por un error inesperado.', '$e');
    } finally {
      isBusy = false;
      currentOperation = null;
      _cancel = null;
      notifyListeners();
    }
  }

  void cancel() {
    _cancel?.cancel();
  }

  void _finish(CopyReport r) {
    final done = 'Copiados ${r.copied}, saltados ${r.skipped}'
        '${r.failed.isEmpty ? '' : ', fallidos ${r.failed.length}'}.';
    if (r.deviceLost) {
      _error('Se ha perdido la conexión con el móvil. $done Faltan ${r.pending} '
          'archivos. Vuelve a conectarlo y repite la copia: seguirá por donde iba.');
    } else if (r.cancelled) {
      successMessage = 'Copia cancelada. $done Faltan ${r.pending} archivos; '
          'al repetirla seguirá por donde iba.';
    } else if (r.failed.isNotEmpty) {
      _error(done, r.failed.map((f) => '${f.name}: ${f.message} ${f.detail ?? ''}').join('\n'));
    } else {
      successMessage = done;
    }
    _log(done);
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

  static String formatBytes(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var v = bytes.toDouble();
    var i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${units[i]}';
  }
}
