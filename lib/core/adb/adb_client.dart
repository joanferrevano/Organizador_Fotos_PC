/// Contrato mínimo para hablar con el móvil. Solo LECTURA: no hay ninguna
/// operación que escriba, mueva o borre nada en el móvil.
library;

enum DeviceStatus { ready, unauthorized, offline, noDevice, adbMissing }

class DeviceInfo {
  final DeviceStatus status;
  final String? serial;
  final String? model;

  /// Nombre comercial («Móvil de ejemplo 5G»), si el móvil lo dice.
  final String? marketName;

  const DeviceInfo(this.status, {this.serial, this.model, this.marketName});

  /// Lo que se enseña: el nombre comercial o, si no hay, el código del modelo.
  String? get displayName => (marketName != null && marketName!.isNotEmpty) ? marketName : model;

  bool get isReady => status == DeviceStatus.ready;
}

/// Una entrada de `ls -l` del móvil.
class RemoteEntry {
  final String name;
  final bool isDirectory;
  final int size;

  /// Hora local del móvil, con resolución de minutos (es lo que da `ls -l`).
  final DateTime? modified;

  const RemoteEntry({
    required this.name,
    required this.isDirectory,
    this.size = 0,
    this.modified,
  });
}

class PullResult {
  final bool ok;
  final bool cancelled;

  /// Salida de error de adb (técnica). Nula si todo fue bien.
  final String? error;

  const PullResult({required this.ok, this.cancelled = false, this.error});

  /// El móvil ya no está (desenchufado, apagado o sin autorizar).
  bool get deviceGone => adbErrorIsDeviceGone(error);
}

/// Permite cancelar una copia en curso.
class CancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }
}

class AdbException implements Exception {
  final String message;
  final String? detail;
  const AdbException(this.message, [this.detail]);

  @override
  String toString() => message;
}

abstract class AdbClient {
  Future<DeviceInfo> deviceInfo();

  /// Nombres de los volúmenes externos de `/storage` (tarjetas SD), sin
  /// `emulated` ni `self`. No hay ningún ID escrito a mano.
  Future<List<String>> storageVolumes();

  /// Contenido de una carpeta, o `null` si no existe o no se puede leer.
  Future<List<RemoteEntry>?> listDir(String path);

  /// Copia [remotePath] a [localPath] conservando la fecha (`pull -a`).
  Future<PullResult> pull(String remotePath, String localPath,
      {CancelToken? cancel});

  /// Tamaño y fecha de un archivo concreto, o `null` si no existe.
  Future<({int size, DateTime modified})?> remoteStat(String path);
}

bool adbErrorIsDeviceGone(String? error) {
  if (error == null) return false;
  final e = error.toLowerCase();
  return e.contains('no devices') ||
      e.contains('device offline') ||
      e.contains('device not found') ||
      e.contains('unauthorized') ||
      e.contains('error: closed') ||
      e.contains('more than one device') ||
      e.contains('device still authorizing');
}

/// Mensaje en español normal para un error de adb. El texto técnico se
/// guarda aparte (en `detail`) para mostrarlo en un desplegable.
String adbErrorMessage(String? error) {
  final e = (error ?? '').toLowerCase();
  if (adbErrorIsDeviceGone(error)) {
    return 'El móvil se ha desconectado. Comprueba el cable y que la '
        'depuración USB siga autorizada.';
  }
  if (e.contains('no space left') || e.contains('disk full')) {
    return 'No queda espacio en el disco del PC. Libera espacio o elige '
        'otra carpeta de destino.';
  }
  if (e.contains('permission denied')) {
    return 'El móvil no deja leer este archivo.';
  }
  if (e.contains('no such file')) {
    return 'El archivo ya no está en el móvil.';
  }
  return 'No se pudo copiar el archivo.';
}
