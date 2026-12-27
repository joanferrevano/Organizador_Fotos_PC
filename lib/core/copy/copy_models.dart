import '../media/media_date.dart';
import '../media/media_types.dart';

/// De dónde se copia. Cada archivo pertenece a UN solo origen.
enum MediaSourceKind { camera, screenshots, capcut, whatsappReceived, whatsappSent, other }

enum VolumeScope { all, internal, sd }

/// Problemas del PC que obligan a parar toda la copia (no sirve de nada
/// seguir intentando el resto de archivos).
enum StopReason { diskFull, destinationMissing, noPermission }

/// Por qué un archivo se deja fuera (y se avisa en el resumen).
enum LeftOutReason { trashed, hidden, stickers, notMedia }

extension LeftOutReasonText on LeftOutReason {
  String get text {
    switch (this) {
      case LeftOutReason.trashed:
        return 'de la papelera de la galería (.trashed-…)';
      case LeftOutReason.hidden:
        return 'ocultos';
      case LeftOutReason.stickers:
        return 'stickers de WhatsApp';
      case LeftOutReason.notMedia:
        return 'que no son fotos ni vídeos';
    }
  }
}

class CopyRequest {
  final Set<MediaSourceKind> sources;
  final DateFilter dateFilter;
  final VolumeScope volume;
  final MediaTypeFilter type;

  /// Rutas completas de las "otras carpetas" elegidas (solo si `other` está).
  final Set<String> otherFolders;

  const CopyRequest({
    required this.sources,
    this.dateFilter = const DateFilter.all(),
    this.volume = VolumeScope.all,
    this.type = MediaTypeFilter.all,
    this.otherFolders = const {},
  });
}

/// Una carpeta con fotos/vídeos que ningún origen cubre (álbumes, Download…).
class OtherFolder {
  final String path;
  final String label;
  final bool onSd;
  final int files;
  final int bytes;

  const OtherFolder({
    required this.path,
    required this.label,
    required this.onSd,
    required this.files,
    required this.bytes,
  });

  String get volumeLabel => onSd ? 'Tarjeta SD' : 'Memoria interna';
}

class PlannedFile {
  final String remotePath;
  final String name;
  final int size;
  final DateTime? modified;
  final MediaDate date;
  final MediaSourceKind source;

  /// Nombre de la carpeta de destino de primer nivel (p. ej. `Cámara`).
  final String folder;

  const PlannedFile({
    required this.remotePath,
    required this.name,
    required this.size,
    required this.modified,
    required this.date,
    required this.source,
    required this.folder,
  });
}

class LeftOut {
  final Map<LeftOutReason, int> counts = {};
  final Map<LeftOutReason, List<String>> examples = {};

  void add(LeftOutReason reason, String name) {
    counts[reason] = (counts[reason] ?? 0) + 1;
    final ex = examples.putIfAbsent(reason, () => []);
    if (ex.length < 3) ex.add(name);
  }

  int get total => counts.values.fold(0, (a, b) => a + b);

  /// "624 de la papelera de la galería (.trashed-…), 3591 stickers de WhatsApp"
  String get summary => [
        for (final r in LeftOutReason.values)
          if ((counts[r] ?? 0) > 0) '${counts[r]} ${r.text}'
      ].join(', ');
}

class CopyPlan {
  final List<PlannedFile> files;
  final LeftOut leftOut;
  final int duplicatesAvoided;
  final List<String> missingFolders;

  /// Sin fecha de ningún tipo y excluidos porque se filtra por fecha.
  final int undatedExcluded;

  const CopyPlan({
    required this.files,
    required this.leftOut,
    this.duplicatesAvoided = 0,
    this.missingFolders = const [],
    this.undatedExcluded = 0,
  });

  int get totalBytes => files.fold(0, (a, f) => a + f.size);

  int countOf(MediaSourceKind k) => files.where((f) => f.source == k).length;
  int bytesOf(MediaSourceKind k) =>
      files.where((f) => f.source == k).fold(0, (a, f) => a + f.size);
}

/// Cuánto hay realmente por copiar (lo que ya está en el destino no cuenta).
class PlanEstimate {
  final int alreadyThereFiles;
  final int toCopyFiles;
  final int toCopyBytes;

  const PlanEstimate(
      {required this.alreadyThereFiles,
      required this.toCopyFiles,
      required this.toCopyBytes});
}

class CopyProgress {
  final int index; // 1..total (archivo en curso)
  final int total;
  final String fileName;
  final int fileBytes;
  final int fileTotal;
  final int bytesDone;
  final int bytesTotal;

  /// Bytes de archivos que ya estaban copiados y se han saltado (no cuentan
  /// para la velocidad ni el tiempo restante).
  final int skippedBytes;

  const CopyProgress({
    required this.index,
    required this.total,
    required this.fileName,
    required this.fileBytes,
    required this.fileTotal,
    required this.bytesDone,
    required this.bytesTotal,
    this.skippedBytes = 0,
  });

  double get fraction => bytesTotal <= 0 ? 0 : (bytesDone / bytesTotal).clamp(0, 1);
}

class FailedFile {
  final String name;
  final String message;
  final String? detail;
  const FailedFile(this.name, this.message, this.detail);
}

class CopyReport {
  final String destination;
  int copied = 0;
  int skipped = 0;
  int bytesCopied = 0;
  final List<FailedFile> failed = [];
  bool cancelled = false;
  bool deviceLost = false;

  /// Si no es null, la copia se paró por un problema del disco o la carpeta.
  StopReason? stopReason;

  /// Archivos que no llegaron a intentarse (cancelación o móvil desconectado).
  int pending = 0;

  CopyReport(this.destination);

  bool get isComplete =>
      !cancelled && !deviceLost && stopReason == null && failed.isEmpty;

  /// Quedan archivos sin copiar (por cancelar, desconexión o un problema).
  bool get isInterrupted => cancelled || deviceLost || stopReason != null;
}
