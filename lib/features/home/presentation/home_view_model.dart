import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;

import '../../../core/adb/adb_client.dart';
import '../../../core/adb/scrcpy_launcher.dart';
import '../../../core/copy/copy_controller.dart';
import '../../../core/copy/copy_models.dart';
import '../../../core/copy/copy_service.dart';
import '../../../core/copy/format.dart';
import '../../../core/copy/media_catalog.dart';
import '../../../core/media/media_date.dart';
import '../../../core/media/media_types.dart';

enum DateMode { all, today, year, month, day }

/// Abre la pantalla del móvil. Se puede cambiar en los tests.
typedef PhoneScreenLauncher = Future<void> Function();

Future<void> _launchScrcpy() async {
  await ScrcpyLauncher.start();
}

/// Abre una carpeta en el explorador del sistema. Se cambia en los tests.
typedef FolderOpener = Future<void> Function(String path);

Future<void> _openFolder(String path) async {
  if (Platform.isWindows) {
    await Process.start('explorer.exe', [path], mode: ProcessStartMode.detached);
  } else if (Platform.isMacOS) {
    await Process.start('open', [path], mode: ProcessStartMode.detached);
  } else {
    await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
  }
}

/// Estado de la pantalla única. El móvil se lee UNA vez al conectarlo
/// (`catalog`); marcar casillas o cambiar fechas solo filtra en memoria.
class HomeViewModel extends CopyController {
  final Duration? pollInterval;
  final PhoneScreenLauncher launchPhoneScreen;
  final FolderOpener openFolderOnPc;
  final DateTime Function() clock;

  /// Pasado este tiempo, antes de copiar se vuelve a leer el móvil.
  final Duration catalogMaxAge;

  HomeViewModel({
    required super.adb,
    super.service,
    super.settings,
    super.guard,
    super.pickFolder,
    super.freeSpace,
    this.pollInterval = const Duration(seconds: 3),
    this.catalogMaxAge = const Duration(minutes: 10),
    PhoneScreenLauncher? launchPhoneScreen,
    FolderOpener? openFolderOnPc,
    DateTime Function()? clock,
  })  : launchPhoneScreen = launchPhoneScreen ?? _launchScrcpy,
        openFolderOnPc = openFolderOnPc ?? _openFolder,
        clock = clock ?? DateTime.now {
    final n = this.clock();
    year = n.year;
    month = n.month;
    day = DateTime(n.year, n.month, n.day);
  }

  // ------------------------------------------------------------ selección

  final Set<MediaSourceKind> selected = {MediaSourceKind.camera};
  final Set<String> otherSelected = {};

  DateMode dateMode = DateMode.all;
  late int year;
  late int month;
  late DateTime day;

  VolumeScope volume = VolumeScope.all;
  MediaTypeFilter type = MediaTypeFilter.all;

  // ------------------------------------------------------------- catálogo

  MediaCatalog? catalog;

  /// Leyendo el móvil (solo al conectar o al pulsar «Actualizar»).
  bool reading = false;
  String? readError;

  CopyPlan? preview;
  Map<MediaSourceKind, SourceSummary> summary = const {};
  PlanEstimate? estimate;
  int? freeBytes;
  int _estimateGen = 0;
  int _readGen = 0;
  Timer? _poller;
  bool _disposed = false;

  List<OtherFolder> get others => catalog?.others ?? const [];
  int get othersFiles => others.fold(0, (a, o) => a + o.files);
  int get othersBytes => others.fold(0, (a, o) => a + o.bytes);

  DateFilter get dateFilter {
    switch (dateMode) {
      case DateMode.all:
        return const DateFilter.all();
      case DateMode.today:
        return DateFilter.today(now: clock());
      case DateMode.year:
        return DateFilter.year(year);
      case DateMode.month:
        return DateFilter.month(year, month);
      case DateMode.day:
        return DateFilter.day(day.year, day.month, day.day);
    }
  }

  CopyRequest get request => CopyRequest(
        sources: {...selected, if (otherSelected.isNotEmpty) MediaSourceKind.other},
        dateFilter: dateFilter,
        volume: volume,
        type: type,
        otherFolders: {...otherSelected},
      );

  bool get hasSelection => selected.isNotEmpty || otherSelected.isNotEmpty;
  bool get deviceReady => device?.isReady ?? false;

  // -------------------------------------------------------------- arranque

  @override
  Future<void> init() async {
    destination = await settings.loadDestination();
    await _loadTheme();
    await _refreshDevice();
    final interval = pollInterval;
    if (interval != null) {
      _poller?.cancel();
      _poller = Timer.periodic(interval, (_) {
        if (!isBusy) _refreshDevice();
      });
    }
  }

  @override
  Future<void> refreshDevice() => _refreshDevice();

  Future<void> _refreshDevice() async {
    final before = device?.status;
    try {
      device = await adb.deviceInfo();
    } catch (_) {
      device = const DeviceInfo(DeviceStatus.adbMissing);
    }
    if (_disposed) return;
    if (before != device!.status) {
      if (deviceReady) {
        notifyListeners();
        unawaited(_readPhone());
        return;
      }
      _clearCatalog();
    }
    notifyListeners();
  }

  void _clearCatalog() {
    _readGen++;
    catalog = null;
    preview = null;
    summary = const {};
    estimate = null;
    reading = false;
    readError = null;
    otherSelected.clear();
  }

  /// «Actualizar»: vuelve a leer el móvil.
  Future<void> refresh() async {
    try {
      device = await adb.deviceInfo();
    } catch (_) {
      device = const DeviceInfo(DeviceStatus.adbMissing);
    }
    if (_disposed) return;
    if (deviceReady) {
      await _readPhone();
    } else {
      _clearCatalog();
      notifyListeners();
    }
  }

  Future<void> _readPhone() async {
    final gen = ++_readGen;
    reading = true;
    readError = null;
    notifyListeners();
    try {
      final c = await service.loadCatalog();
      if (gen != _readGen || _disposed) return;
      catalog = c;
      otherSelected.removeWhere((p) => !c.others.any((o) => o.path == p));
      _recompute();
    } on DeviceNotReady catch (e) {
      if (gen != _readGen || _disposed) return;
      device = DeviceInfo(e.status);
      _clearCatalog();
    } catch (_) {
      if (gen != _readGen || _disposed) return;
      catalog = null;
      preview = null;
      readError =
          'No se ha podido leer el móvil. Comprueba el cable y pulsa «Actualizar».';
    } finally {
      if (gen == _readGen && !_disposed) {
        reading = false;
        notifyListeners();
      }
    }
  }

  // ----------------------------------------------------------------- tema

  ThemeMode themeMode = ThemeMode.system;

  Future<void> _loadTheme() async {
    final t = await settings.loadTheme();
    themeMode = t == 'light'
        ? ThemeMode.light
        : t == 'dark'
            ? ThemeMode.dark
            : ThemeMode.system;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode m) async {
    themeMode = m;
    notifyListeners();
    await settings.saveTheme(m == ThemeMode.light
        ? 'light'
        : m == ThemeMode.dark
            ? 'dark'
            : 'system');
  }

  // -------------------------------------------------------- cambios del usuario

  void toggleSource(MediaSourceKind k, bool on) {
    on ? selected.add(k) : selected.remove(k);
    _recompute();
    notifyListeners();
  }

  void toggleOther(String path, bool on) {
    on ? otherSelected.add(path) : otherSelected.remove(path);
    _recompute();
    notifyListeners();
  }

  void setDateMode(DateMode m) {
    dateMode = m;
    _recompute();
    notifyListeners();
  }

  void setYear(int y) {
    year = y;
    _recompute();
    notifyListeners();
  }

  void setMonth(int m) {
    month = m;
    _recompute();
    notifyListeners();
  }

  void setDay(DateTime d) {
    day = d;
    _recompute();
    notifyListeners();
  }

  void setVolume(VolumeScope v) {
    volume = v;
    _recompute();
    notifyListeners();
  }

  void setType(MediaTypeFilter t) {
    type = t;
    _recompute();
    notifyListeners();
  }

  // ----------------------------------------------------- filtrar en memoria

  /// Instantáneo: no habla con el móvil. Lo único lento (mirar qué hay ya en
  /// la carpeta de destino) va aparte y no bloquea nada.
  void _recompute() {
    final c = catalog;
    if (c == null) {
      preview = null;
      summary = const {};
      estimate = null;
      return;
    }
    final r = request;
    summary = c.summary(r);
    preview = hasSelection ? c.plan(r) : null;
    estimate = null;
    unawaited(_updateEstimate());
  }

  Future<void> _updateEstimate() async {
    final gen = ++_estimateGen;
    final plan = preview;
    final dest = destination;
    if (plan == null || plan.files.isEmpty || dest == null) {
      estimate = null;
      if (dest != null) {
        final f = await freeSpace(dest);
        if (gen == _estimateGen && !_disposed) {
          freeBytes = f;
          notifyListeners();
        }
      }
      return;
    }
    try {
      final est = await service.estimate(plan, dest);
      final free = await freeSpace(dest);
      if (gen != _estimateGen || _disposed) return;
      estimate = est;
      freeBytes = free;
      notifyListeners();
    } catch (_) {
      // Sin estimación se usa el plan tal cual.
    }
  }

  @override
  Future<String?> chooseDestination() async {
    final r = await super.chooseDestination();
    if (r != null) {
      await _updateEstimate();
      if (!_disposed) notifyListeners();
    }
    return r;
  }

  // ------------------------------------------------------- botón «Copiar»

  static const _margin = 100 * 1024 * 1024;

  /// Por qué no se puede copiar ahora, o `null` si se puede.
  String? get blockReason {
    final d = device;
    if (d == null) return 'Buscando el móvil…';
    if (!d.isReady) {
      return d.status == DeviceStatus.unauthorized
          ? 'Permite la conexión en el móvil para poder copiar.'
          : 'Conecta el móvil para poder copiar.';
    }
    if (isBusy) return 'Hay una copia en marcha.';
    if (reading) return 'Leyendo el móvil por primera vez…';
    if (readError != null) return readError;
    if (!hasSelection) return 'Marca qué quieres copiar.';
    final plan = preview;
    if (plan == null) return 'Leyendo el móvil por primera vez…';
    if (plan.files.isEmpty) {
      return 'No hay archivos con esta selección. Prueba con otras fechas u opciones.';
    }
    if (destination == null) return 'Elige dónde guardar las copias.';
    final est = estimate;
    if (est != null && est.toCopyFiles == 0) {
      return 'Todo esto ya está en la carpeta de destino.';
    }
    final free = freeBytes;
    if (est != null && free != null && est.toCopyBytes + _margin > free) {
      return 'No hay espacio suficiente en el disco de destino: faltan unos '
          '${formatBytes(est.toCopyBytes + _margin - free)}.';
    }
    return null;
  }

  bool get canCopy => blockReason == null;

  /// Pasos de la copia: la carpeta de destino vuelve a validarse al empezar.

  /// Texto del botón: dice lo que va a hacer.
  String get copyLabel {
    final plan = preview;
    if (plan == null || plan.files.isEmpty) return 'Copiar';
    final est = estimate;
    final files = est?.toCopyFiles ?? plan.files.length;
    final bytes = est?.toCopyBytes ?? plan.totalBytes;
    if (files == 0) return 'Copiar';
    return 'Copiar ${filesText(files)} · ${formatBytes(bytes)}';
  }

  Future<void> copyNow() async {
    if (!canCopy) return;
    await _copyWithFreshCatalog();
  }

  Future<void> _copyWithFreshCatalog() async {
    var c = catalog;
    if (c == null || clock().difference(c.loadedAt) > catalogMaxAge) {
      await _readPhone();
      c = catalog;
      if (c == null) return;
    }
    await start(request, operation: 'Copiando', ready: c.plan(request));
    _recompute();
    notifyListeners();
  }

  // ------------------------------------------------------------- resultado

  /// Hay un resultado que enseñar (la copia ha terminado o se ha parado).
  bool get hasResult => report != null && !isBusy;

  /// Se puede seguir donde se quedó: faltan archivos y el móvil está listo.
  bool get canResume {
    final r = report;
    return r != null && !isBusy && r.isInterrupted && r.pending > 0 && deviceReady;
  }

  /// Hay fallidos que se pueden reintentar con el móvil listo.
  bool get canRetry {
    final r = report;
    return r != null && !isBusy && r.failed.isNotEmpty && deviceReady;
  }

  /// «Seguir copiando» y «Reintentar» hacen lo mismo: repetir la misma copia.
  /// Lo ya copiado se salta solo; solo se copia lo que falta o falló.
  Future<void> resumeCopy() async {
    if (isBusy || !deviceReady) return;
    await _copyWithFreshCatalog();
  }

  /// Vuelve a la pantalla de elegir qué copiar.
  void closeResult() => dismissReport();

  Future<void> openResultFolder() async {
    final d = report?.destination ?? destination;
    if (d == null) return;
    try {
      if (!await Directory(d).exists()) {
        errorMessage = 'La carpeta ya no existe: $d';
        notifyListeners();
        return;
      }
      await openFolderOnPc(d);
    } catch (e) {
      errorMessage = 'No se ha podido abrir la carpeta.';
      errorDetail = '$e';
      notifyListeners();
    }
  }

  // ------------------------------------------------------- pantalla del móvil

  bool openingPhoneScreen = false;

  /// Abre scrcpy. Si ya se está abriendo, ignora las pulsaciones repetidas.
  Future<void> openPhoneScreen() async {
    if (openingPhoneScreen) return;
    openingPhoneScreen = true;
    phoneScreenError = null;
    phoneScreenDetail = null;
    notifyListeners();
    try {
      await launchPhoneScreen();
    } catch (e) {
      phoneScreenError = 'No se ha podido abrir la pantalla del móvil. '
          'Comprueba que el móvil sigue conectado y desbloqueado.';
      phoneScreenDetail = '$e'.replaceFirst('Exception: ', '');
    } finally {
      openingPhoneScreen = false;
      if (!_disposed) notifyListeners();
    }
  }

  String? phoneScreenError;
  String? phoneScreenDetail;

  @override
  void dispose() {
    _disposed = true;
    _poller?.cancel();
    super.dispose();
  }
}
