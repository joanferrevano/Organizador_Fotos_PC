import 'package:path/path.dart' as p;

import '../media/media_date.dart';
import '../media/media_types.dart';
import 'copy_models.dart';

/// Un archivo del móvil tal como se leyó UNA vez, con todos los orígenes
/// que podrían reclamarlo (p. ej. un vídeo de CapCut: CapCut y Cámara).
class CatalogFile {
  final String remotePath;
  final String name;
  final int size;
  final DateTime? modified;
  final MediaDate date;
  final bool onSd;

  /// En WhatsApp no importa de qué memoria se pida.
  final bool volumeAgnostic;
  final Set<MediaSourceKind> claimants;

  /// Carpeta de «Otras carpetas» a la que pertenece, si es el caso.
  final String? otherPath;

  const CatalogFile({
    required this.remotePath,
    required this.name,
    required this.size,
    required this.modified,
    required this.date,
    required this.onSd,
    required this.volumeAgnostic,
    required this.claimants,
    this.otherPath,
  });
}

/// Algo que no se copia (papelera, ocultos, stickers…), para poder avisar.
class CatalogLeftOut {
  final LeftOutReason reason;
  final String name;
  final Set<MediaSourceKind> claimants;
  final bool onSd;
  final bool volumeAgnostic;
  final String? otherPath;

  const CatalogLeftOut(this.reason, this.name, this.claimants,
      {this.onSd = false, this.volumeAgnostic = false, this.otherPath});
}

/// Qué hay en un origen con los filtros actuales (marcado o no).
class SourceSummary {
  final int files;
  final int bytes;
  const SourceSummary(this.files, this.bytes);
}

/// Todo el contenido multimedia del móvil, leído una sola vez. Con él, cambiar
/// una casilla o una fecha es filtrar en memoria: instantáneo.
class MediaCatalog {
  final List<CatalogFile> files;
  final List<CatalogLeftOut> leftOut;
  final List<OtherFolder> others;
  final List<String> missingFolders;
  final DateTime loadedAt;

  MediaCatalog({
    required this.files,
    required this.leftOut,
    required this.others,
    this.missingFolders = const [],
    DateTime? loadedAt,
  }) : loadedAt = loadedAt ?? DateTime.now();

  static const claimOrder = [
    MediaSourceKind.capcut,
    MediaSourceKind.camera,
    MediaSourceKind.screenshots,
    MediaSourceKind.whatsappReceived,
    MediaSourceKind.whatsappSent,
    MediaSourceKind.other,
  ];

  static const folderNames = {
    MediaSourceKind.camera: 'Cámara',
    MediaSourceKind.screenshots: 'Capturas',
    MediaSourceKind.capcut: 'CapCut',
    MediaSourceKind.whatsappReceived: 'WhatsApp - Recibidas',
    MediaSourceKind.whatsappSent: 'WhatsApp - Enviadas',
    MediaSourceKind.other: 'Otras carpetas',
  };

  /// `/storage/X/DCIM/Concierto` → `DCIM - Concierto`.
  static String albumName(String dir) {
    final parts = dir.split('/').where((s) => s.isNotEmpty).toList();
    final rest = parts.skip(parts.length > 2 && parts[1] == 'emulated' ? 3 : 2).toList();
    return rest.isEmpty ? 'Raíz' : rest.join(' - ');
  }

  static bool _volumeOk(VolumeScope scope, bool onSd, bool agnostic) =>
      agnostic || scope == VolumeScope.all || (onSd ? scope == VolumeScope.sd : scope == VolumeScope.internal);

  /// Los orígenes marcados que de verdad reclaman este archivo.
  static Set<MediaSourceKind> _selectedClaimants(
      Set<MediaSourceKind> claimants, String? otherPath, CopyRequest r) {
    final out = <MediaSourceKind>{};
    for (final k in claimants) {
      if (!r.sources.contains(k)) continue;
      if (k == MediaSourceKind.other && !r.otherFolders.contains(otherPath)) continue;
      out.add(k);
    }
    return out;
  }

  /// El plan de una petición, calculado en memoria. Da exactamente lo mismo
  /// que `CopyService.scan` leyendo el móvil.
  CopyPlan plan(CopyRequest r) {
    final planned = <PlannedFile>[];
    var duplicates = 0, undated = 0;
    for (final f in files) {
      final sel = _selectedClaimants(f.claimants, f.otherPath, r);
      if (sel.isEmpty) continue;
      if (!_volumeOk(r.volume, f.onSd, f.volumeAgnostic)) continue;
      if (!MediaTypes.matches(f.name, r.type)) continue;
      if (!r.dateFilter.matches(f.date)) {
        if (!f.date.hasDate) undated += sel.length;
        continue;
      }
      duplicates += sel.length - 1;
      final source = claimOrder.firstWhere(sel.contains);
      planned.add(PlannedFile(
        remotePath: f.remotePath,
        name: f.name,
        size: f.size,
        modified: f.modified,
        date: f.date,
        source: source,
        folder: source == MediaSourceKind.other
            ? p.posix.join(folderNames[source]!, albumName(f.otherPath!))
            : folderNames[source]!,
      ));
    }
    final left = LeftOut();
    for (final l in leftOut) {
      final sel = _selectedClaimants(l.claimants, l.otherPath, r);
      if (sel.isEmpty) continue;
      if (!_volumeOk(r.volume, l.onSd, l.volumeAgnostic)) continue;
      left.add(l.reason, l.name);
    }
    return CopyPlan(
      files: planned,
      leftOut: left,
      duplicatesAvoided: duplicates,
      missingFolders: missingFolders,
      undatedExcluded: undated,
    );
  }

  /// Cuántos archivos y cuánto ocupa cada origen con los filtros de
  /// fecha, tipo y memoria de [r], esté marcado o no.
  Map<MediaSourceKind, SourceSummary> summary(CopyRequest r) {
    final n = <MediaSourceKind, int>{};
    final b = <MediaSourceKind, int>{};
    for (final f in files) {
      if (!_volumeOk(r.volume, f.onSd, f.volumeAgnostic)) continue;
      if (!MediaTypes.matches(f.name, r.type)) continue;
      if (!r.dateFilter.matches(f.date)) continue;
      for (final k in f.claimants) {
        if (k == MediaSourceKind.other) continue;
        n[k] = (n[k] ?? 0) + 1;
        b[k] = (b[k] ?? 0) + f.size;
      }
    }
    return {
      for (final k in MediaSourceKind.values)
        if (k != MediaSourceKind.other) k: SourceSummary(n[k] ?? 0, b[k] ?? 0),
    };
  }
}
