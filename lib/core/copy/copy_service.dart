import 'dart:io';

import 'package:path/path.dart' as p;

import '../adb/adb_client.dart';
import '../media/media_date.dart';
import '../media/media_types.dart';
import 'copy_models.dart';
import 'media_catalog.dart';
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

  /// Lee el móvil y devuelve lo que se copiaría con [request]. Para filtrar
  /// muchas veces, mejor `loadCatalog()` una vez y `catalog.plan(...)`.
  Future<CopyPlan> scan(CopyRequest request) async =>
      (await loadCatalog()).plan(request);

  static String albumName(String dir) => MediaCatalog.albumName(dir);

  // ---------------------------------------------------- otras carpetas

  /// Carpetas con fotos/vídeos que Cámara, Capturas, CapCut y WhatsApp no
  /// cubren (álbumes de DCIM, Pictures, Movies, Download…), en interno y SD.
  Future<List<OtherFolder>> discoverOtherFolders(
      {VolumeScope scope = VolumeScope.all}) async {
    await ensureDevice();
    return [for (final w in await _walkOthers(scope)) w.folder];
  }

  Future<List<({OtherFolder folder, List<RemoteEntry> entries})>> _walkOthers(
      VolumeScope scope) async {
    final found = <({OtherFolder folder, List<RemoteEntry> entries})>[];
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
          found.add((
            folder: OtherFolder(
                path: dir, label: albumName(dir), onSd: v.sd, files: count, bytes: bytes),
            entries: entries,
          ));
        }
      }

      for (final top in const ['DCIM', 'Pictures', 'Movies', 'Download']) {
        await walk('${v.root}/$top', 0);
      }
    }
    found.sort((a, b) {
      final c = a.folder.onSd == b.folder.onSd ? 0 : (a.folder.onSd ? 1 : -1);
      return c != 0 ? c : a.folder.label.compareTo(b.folder.label);
    });
    return found;
  }

  // ------------------------------------------------------------ catálogo

  /// Lee el móvil UNA vez (todas las memorias y todos los orígenes). Después,
  /// `catalog.plan(...)` filtra en memoria sin volver a hablar con el móvil.
  Future<MediaCatalog> loadCatalog() async {
    await ensureDevice();
    final files = <CatalogFile>[];
    final left = <CatalogLeftOut>[];
    final missing = <String>[];

    void ingest(List<RemoteEntry> entries, Set<MediaSourceKind> kinds,
        {required bool onSd, bool agnostic = false, String? otherPath, required String dir}) {
      for (final e in entries) {
        if (e.isDirectory) continue;
        final claimants = {...kinds};
        if (kinds.contains(MediaSourceKind.camera) && MediaTypes.isCapCut(e.name)) {
          claimants.add(MediaSourceKind.capcut);
        }
        if (e.name.startsWith('.')) {
          left.add(CatalogLeftOut(
              e.name.startsWith('.trashed') ? LeftOutReason.trashed : LeftOutReason.hidden,
              e.name, claimants,
              onSd: onSd, volumeAgnostic: agnostic, otherPath: otherPath));
        } else if (!MediaTypes.isMedia(e.name)) {
          left.add(CatalogLeftOut(LeftOutReason.notMedia, e.name, claimants,
              onSd: onSd, volumeAgnostic: agnostic, otherPath: otherPath));
        } else {
          files.add(CatalogFile(
            remotePath: '$dir/${e.name}',
            name: e.name,
            size: e.size,
            modified: e.modified,
            date: MediaDateParser.resolve(e.name, e.modified),
            onSd: onSd,
            volumeAgnostic: agnostic,
            claimants: claimants,
            otherPath: otherPath,
          ));
        }
      }
    }

    Future<void> read(String dir, Set<MediaSourceKind> kinds,
        {required bool onSd, bool agnostic = false}) async {
      final entries = await adb.listDir(dir);
      if (entries == null) {
        missing.add(dir);
        return;
      }
      ingest(entries, kinds, onSd: onSd, agnostic: agnostic, dir: dir);
    }

    // Las lecturas son independientes: se hacen varias a la vez para que la
    // primera lectura (la única lenta) tarde menos.
    final jobs = <Future<void> Function()>[];
    for (final v in await _volumes(VolumeScope.all)) {
      jobs.add(() => read('${v.root}/DCIM/Camera', {MediaSourceKind.camera}, onSd: v.sd));
      jobs.add(() => read('${v.root}/DCIM/Screenshots', {MediaSourceKind.screenshots}, onSd: v.sd));
      jobs.add(() => read('${v.root}/Pictures/Screenshots', {MediaSourceKind.screenshots}, onSd: v.sd));
    }
    for (final b in const [_waScoped, _waLegacy]) {
      for (final d in const [
        'WhatsApp Images', 'WhatsApp Images/Private',
        'WhatsApp Video', 'WhatsApp Video/Private',
        'WhatsApp Animated Gifs', 'WhatsApp Animated Gifs/Private',
      ]) {
        jobs.add(() => read('$b/$d', {MediaSourceKind.whatsappReceived}, onSd: false, agnostic: true));
      }
      for (final d in const [
        'WhatsApp Images/Sent', 'WhatsApp Video/Sent', 'WhatsApp Animated Gifs/Sent',
      ]) {
        jobs.add(() => read('$b/$d', {MediaSourceKind.whatsappSent}, onSd: false, agnostic: true));
      }
      // Notas de vídeo: una carpeta por semana.
      jobs.add(() async {
        final weeks = await adb.listDir('$b/WhatsApp Video Notes');
        for (final w in weeks ?? <RemoteEntry>[]) {
          if (w.isDirectory) {
            await read('$b/WhatsApp Video Notes/${w.name}', {MediaSourceKind.whatsappReceived},
                onSd: false, agnostic: true);
          } else {
            ingest([w], {MediaSourceKind.whatsappReceived},
                onSd: false, agnostic: true, dir: '$b/WhatsApp Video Notes');
          }
        }
      });
      for (final d in const ['WhatsApp Stickers', 'WhatsApp Backup Excluded Stickers']) {
        jobs.add(() async {
          for (final e in await adb.listDir('$b/$d') ?? <RemoteEntry>[]) {
            if (!e.isDirectory && !e.name.startsWith('.')) {
              left.add(CatalogLeftOut(LeftOutReason.stickers, e.name,
                  {MediaSourceKind.whatsappReceived, MediaSourceKind.whatsappSent},
                  volumeAgnostic: true));
            }
          }
        });
      }
    }
    final others = <OtherFolder>[];
    jobs.add(() async {
      for (final w in await _walkOthers(VolumeScope.all)) {
        others.add(w.folder);
        ingest(w.entries, {MediaSourceKind.other},
            onSd: w.folder.onSd, otherPath: w.folder.path, dir: w.folder.path);
      }
    });
    // Hasta 4 lecturas a la vez.
    var next = 0;
    Future<void> worker() async {
      while (next < jobs.length) {
        await jobs[next++]();
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
    others.sort((a, b) {
      final c = a.onSd == b.onSd ? 0 : (a.onSd ? 1 : -1);
      return c != 0 ? c : a.label.compareTo(b.label);
    });
    files.sort((a, b) => a.remotePath.compareTo(b.remotePath));
    return MediaCatalog(files: files, leftOut: left, others: others, missingFolders: missing);
  }

  // --------------------------------------------------------- estimación

  String targetDir(PlannedFile f, String destRoot) {
    final parts = [destRoot, ...f.folder.split('/'), f.date.yearFolder];
    final month = f.date.monthFolder;
    if (month != null) parts.add(month);
    return p.joinAll(parts);
  }

  /// Cuánto queda realmente por copiar (lo que ya está igual en el destino no
  /// cuenta). No copia nada. Lee cada carpeta del destino una sola vez.
  Future<PlanEstimate> estimate(CopyPlan plan, String destRoot) async {
    var there = 0, files = 0, bytes = 0;
    final listed = <String, Set<String>?>{};
    Future<Set<String>?> namesIn(String dir) async {
      if (listed.containsKey(dir)) return listed[dir];
      Set<String>? names;
      final d = Directory(dir);
      if (await d.exists()) {
        names = {
          await for (final e in d.list(followLinks: false))
            if (e is File) p.basename(e.path).toLowerCase()
        };
      }
      return listed[dir] = names;
    }

    for (final f in plan.files) {
      final dir = targetDir(f, destRoot);
      final names = await namesIn(dir);
      String? existing;
      if (names != null && names.contains(f.name.toLowerCase())) {
        existing = await copier.findIdentical(
            destDir: dir,
            name: f.name,
            remoteSize: f.size,
            remoteModified: f.modified);
      }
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
    var skippedBytes = 0;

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
            skippedBytes: skippedBytes,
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
          skippedBytes += f.size;
        case CopyKind.cancelled:
          report.cancelled = true;
          report.pending = total - i;
        case CopyKind.failed:
          if (outcome.stop != null) {
            report.stopReason = outcome.stop;
            report.pending = total - i;
            break;
          }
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
      if (report.cancelled || report.deviceLost || report.stopReason != null) break;
    }
    return report;
  }
}
