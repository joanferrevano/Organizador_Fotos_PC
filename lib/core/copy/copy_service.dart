import 'package:path/path.dart' as p;

import '../adb/adb_client.dart';
import '../media/media_date.dart';
import '../media/media_types.dart';
import 'copy_models.dart';
import 'safe_copier.dart';

class DeviceNotReady implements Exception {
  final DeviceStatus status;
  const DeviceNotReady(this.status);
}

/// Motor común de Cámara, Capturas, CapCut, WhatsApp y Otras carpetas:
/// escanear (sin copiar), estimar y copiar. Solo lee del móvil.
class CopyService {
  final AdbClient adb;
  final SafeCopier copier;

  static const internalRoot = '/storage/emulated/0';
  static const _waScoped = '$internalRoot/Android/media/com.whatsapp/WhatsApp/Media';
  static const _waLegacy = '$internalRoot/WhatsApp/Media';

  CopyService(this.adb, {SafeCopier? copier}) : copier = copier ?? SafeCopier(adb);

  static const folderNames = {
    MediaSourceKind.camera: 'Cámara',
    MediaSourceKind.screenshots: 'Capturas',
    MediaSourceKind.capcut: 'CapCut',
    MediaSourceKind.whatsappReceived: 'WhatsApp - Recibidas',
    MediaSourceKind.whatsappSent: 'WhatsApp - Enviadas',
    MediaSourceKind.other: 'Otras carpetas',
  };

  // Un archivo que entra por dos orígenes se queda con el primero de esta lista
  // (CapCut antes que Cámara: los vídeos de CapCut están dentro de DCIM/Camera).
  static const _claimOrder = [
    MediaSourceKind.capcut,
    MediaSourceKind.camera,
    MediaSourceKind.screenshots,
    MediaSourceKind.whatsappReceived,
    MediaSourceKind.whatsappSent,
    MediaSourceKind.other,
  ];

  // ------------------------------------------------------------- volúmenes

  Future<List<({String root, bool sd})>> _volumes(VolumeScope scope) async {
    final list = <({String root, bool sd})>[];
    if (scope != VolumeScope.sd) list.add((root: internalRoot, sd: false));
    if (scope != VolumeScope.internal) {
      for (final v in await adb.storageVolumes()) {
        list.add((root: '/storage/$v', sd: true));
      }
    }
    return list;
  }

  Future<DeviceInfo> ensureDevice() async {
    final info = await adb.deviceInfo();
    if (!info.isReady) throw DeviceNotReady(info.status);
    return info;
  }

  // ----------------------------------------------------------------- escaneo

  Future<CopyPlan> scan(CopyRequest request) async {
    await ensureDevice();
    final volumes = await _volumes(request.volume);
    final files = <PlannedFile>[];
    final claimed = <String>{};
    final seenLeftOut = <String>{};
    final leftOut = LeftOut();
    final missing = <String>[];
    var duplicates = 0;
    var undated = 0;

    for (final source in _claimOrder.where(request.sources.contains)) {
      for (final dir in _dirsFor(source, volumes, request)) {
        final entries = await adb.listDir(dir);
        if (entries == null) {
          if (!missing.contains(dir)) missing.add(dir);
          continue;
        }
        for (final e in entries) {
          if (e.isDirectory) continue;
          final path = '$dir/${e.name}';

          // Cada origen decide si el archivo le corresponde.
          if (source == MediaSourceKind.capcut && !MediaTypes.isCapCut(e.name)) {
            continue;
          }
          if (e.name.startsWith('.')) {
            if (seenLeftOut.add(path)) {
              leftOut.add(
                  e.name.startsWith('.trashed')
                      ? LeftOutReason.trashed
                      : LeftOutReason.hidden,
                  e.name);
            }
            continue;
          }
          if (!MediaTypes.isMedia(e.name)) {
            if (seenLeftOut.add(path)) leftOut.add(LeftOutReason.notMedia, e.name);
            continue;
          }
          if (!MediaTypes.matches(e.name, request.type)) continue;

          final date = MediaDateParser.resolve(e.name, e.modified);
          if (!request.dateFilter.matches(date)) {
            if (!date.hasDate) undated++;
            continue;
          }
          if (!claimed.add(path)) {
            duplicates++;
            continue;
          }
          files.add(PlannedFile(
            remotePath: path,
            name: e.name,
            size: e.size,
            modified: e.modified,
            date: date,
            source: source,
            folder: _folderFor(source, dir),
          ));
        }
      }
    }

    // Stickers de WhatsApp: no se copian, pero se cuentan para el aviso.
    if (request.sources.contains(MediaSourceKind.whatsappReceived) ||
        request.sources.contains(MediaSourceKind.whatsappSent)) {
      for (final base in const [_waScoped, _waLegacy]) {
        for (final d in const ['WhatsApp Stickers', 'WhatsApp Backup Excluded Stickers']) {
          for (final e in await adb.listDir('$base/$d') ?? <RemoteEntry>[]) {
            if (!e.isDirectory && !e.name.startsWith('.')) {
              leftOut.add(LeftOutReason.stickers, e.name);
            }
          }
        }
      }
    }

    return CopyPlan(
      files: files,
      leftOut: leftOut,
      duplicatesAvoided: duplicates,
      missingFolders: missing,
      undatedExcluded: undated,
    );
  }

  List<String> _dirsFor(MediaSourceKind source, List<({String root, bool sd})> volumes,
      CopyRequest request) {
    switch (source) {
      case MediaSourceKind.camera:
      case MediaSourceKind.capcut:
        return [for (final v in volumes) '${v.root}/DCIM/Camera'];
      case MediaSourceKind.screenshots:
        return [
          for (final v in volumes) ...['${v.root}/DCIM/Screenshots', '${v.root}/Pictures/Screenshots']
        ];
      case MediaSourceKind.whatsappReceived:
        return [
          for (final b in const [_waScoped, _waLegacy]) ...[
            '$b/WhatsApp Images', '$b/WhatsApp Images/Private',
            '$b/WhatsApp Video', '$b/WhatsApp Video/Private',
          ]
        ];
      case MediaSourceKind.whatsappSent:
        return [
          for (final b in const [_waScoped, _waLegacy]) ...[
            '$b/WhatsApp Images/Sent', '$b/WhatsApp Video/Sent',
          ]
        ];
      case MediaSourceKind.other:
        return request.otherFolders.toList();
    }
  }

  String _folderFor(MediaSourceKind source, String dir) {
    if (source != MediaSourceKind.other) return folderNames[source]!;
    return p.posix.join(folderNames[source]!, albumName(dir));
  }

  /// `/storage/X/DCIM/The Weeknd Concierto` → `DCIM - The Weeknd Concierto`.
  static String albumName(String dir) {
    final parts = dir.split('/').where((s) => s.isNotEmpty).toList();
    // [storage, emulated, 0, …] o [storage, ABCD-1234, …]
    final rest = parts.skip(parts.length > 2 && parts[1] == 'emulated' ? 3 : 2).toList();
    return rest.isEmpty ? 'Raíz' : rest.join(' - ');
  }

  // ---------------------------------------------------- otras carpetas

  /// Carpetas con fotos/vídeos que Cámara, Capturas, CapCut y WhatsApp no
  /// cubren (álbumes de DCIM, Pictures, Movies, Download…), en interno y SD.
  Future<List<OtherFolder>> discoverOtherFolders(
      {VolumeScope scope = VolumeScope.all}) async {
    await ensureDevice();
    final found = <OtherFolder>[];
    for (final v in await _volumes(scope)) {
      final covered = {
        '${v.root}/DCIM/Camera',
        '${v.root}/DCIM/Screenshots',
        '${v.root}/Pictures/Screenshots',
      };
      Future<void> walk(String dir, int depth) async {
        if (covered.contains(dir)) return;
        final entries = await adb.listDir(dir);
        if (entries == null) return;
        var count = 0, bytes = 0;
        for (final e in entries) {
          if (e.isDirectory) {
            if (depth < 4 && !e.name.startsWith('.') && e.name != 'thumbnails') {
              await walk('$dir/${e.name}', depth + 1);
            }
          } else if (!e.name.startsWith('.') && MediaTypes.isMedia(e.name)) {
            count++;
            bytes += e.size;
          }
        }
        if (count > 0) {
          found.add(OtherFolder(
              path: dir, label: albumName(dir), onSd: v.sd, files: count, bytes: bytes));
        }
      }

      for (final top in const ['DCIM', 'Pictures', 'Movies', 'Download']) {
        await walk('${v.root}/$top', 0);
      }
    }
    found.sort((a, b) {
      final c = a.onSd == b.onSd ? 0 : (a.onSd ? 1 : -1);
      return c != 0 ? c : a.label.compareTo(b.label);
    });
    return found;
  }

  // --------------------------------------------------------- estimación

  String targetDir(PlannedFile f, String destRoot) {
    final parts = [destRoot, ...f.folder.split('/'), f.date.yearFolder];
    final month = f.date.monthFolder;
    if (month != null) parts.add(month);
    return p.joinAll(parts);
  }

  /// Cuánto queda realmente por copiar (lo que ya está igual en el destino no
  /// cuenta). No copia nada.
  Future<PlanEstimate> estimate(CopyPlan plan, String destRoot) async {
    var there = 0, files = 0, bytes = 0;
    for (final f in plan.files) {
      final existing = await copier.findIdentical(
          destDir: targetDir(f, destRoot),
          name: f.name,
          remoteSize: f.size,
          remoteModified: f.modified);
      if (existing != null) {
        there++;
      } else {
        files++;
        bytes += f.size;
      }
    }
    return PlanEstimate(alreadyThereFiles: there, toCopyFiles: files, toCopyBytes: bytes);
  }

  // ------------------------------------------------------------- copia

  /// Copia el plan. Si el móvil se desconecta, para y lo dice; al repetir, lo
  /// ya copiado se salta y sigue por donde iba.
  Future<CopyReport> run(
    CopyPlan plan,
    String destRoot, {
    void Function(CopyProgress)? onProgress,
    CancelToken? cancel,
  }) async {
    final report = CopyReport(destRoot);
    final total = plan.files.length;
    final bytesTotal = plan.totalBytes;
    var bytesBefore = 0;

    for (var i = 0; i < total; i++) {
      final f = plan.files[i];
      if (cancel?.isCancelled ?? false) {
        report.cancelled = true;
        report.pending = total - i;
        break;
      }
      void emit(int fileBytes) => onProgress?.call(CopyProgress(
            index: i + 1,
            total: total,
            fileName: f.name,
            fileBytes: fileBytes,
            fileTotal: f.size,
            bytesDone: bytesBefore + fileBytes,
            bytesTotal: bytesTotal,
          ));
      emit(0);

      final outcome = await copier.copyFile(
        remotePath: f.remotePath,
        remoteSize: f.size,
        remoteModified: f.modified,
        destDir: targetDir(f, destRoot),
        name: f.name,
        cancel: cancel,
        onBytes: emit,
      );
      bytesBefore += f.size;

      switch (outcome.kind) {
        case CopyKind.copied:
          report.copied++;
          report.bytesCopied += f.size;
        case CopyKind.skipped:
          report.skipped++;
        case CopyKind.cancelled:
          report.cancelled = true;
          report.pending = total - i;
        case CopyKind.failed:
          var lost = outcome.deviceGone;
          if (!lost) lost = !(await adb.deviceInfo()).isReady;
          if (lost) {
            // No es un fallo del archivo: el móvil ya no está. Este archivo
            // y los siguientes quedan pendientes para repetir la copia.
            report.deviceLost = true;
            report.pending = total - i;
          } else {
            report.failed.add(FailedFile(
                f.name, outcome.message ?? 'No se pudo copiar.', outcome.detail));
          }
      }
      if (report.cancelled || report.deviceLost) break;
    }
    return report;
  }
}
