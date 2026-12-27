import 'dart:async';


import '../../../core/adb/adb_client.dart';
import '../../../core/adb/listing_cache.dart';
import '../../../core/adb/scrcpy_launcher.dart';
import '../../../core/copy/copy_controller.dart';
import '../../../core/copy/copy_models.dart';
import '../../../core/copy/copy_service.dart';
import '../../../core/copy/format.dart';
import '../../../core/media/media_date.dart';
import '../../../core/media/media_types.dart';

enum DateMode { all, today, year, month, day }

/// Abre la pantalla del móvil. Se puede cambiar en los tests.
typedef PhoneScreenLauncher = Future<void> Function();

Future<void> _launchScrcpy() async {
  await ScrcpyLauncher.start();
}

/// Estado de la pantalla única: qué se ha marcado, la vista previa
/// («Copiar 419 archivos · 6,2 GB») y el motivo si no se puede copiar.
class HomeViewModel extends CopyController {
  final Duration debounce;
  final Duration? pollInterval;
  final PhoneScreenLauncher launchPhoneScreen;
  final DateTime Function() clock;
  late final ListingCache _cache;
  late final CopyService _previewService;

  HomeViewModel({
    required super.adb,
    super.service,
    super.settings,
    super.guard,
    super.pickFolder,
    super.freeSpace,
    this.debounce = const Duration(milliseconds: 350),
    this.pollInterval = const Duration(seconds: 3),
    PhoneScreenLauncher? launchPhoneScreen,
    DateTime Function()? clock,
  })  : launchPhoneScreen = launchPhoneScreen ?? _launchScrcpy,
        clock = clock ?? DateTime.now {
    _cache = ListingCache(adb);
    _previewService = CopyService(_cache);
    final n = this.clock();
    year = n.year;
    month = n.month;
    day = DateTime(n.year, n.month, n.day);
  }

  // ------------------------------------------------------------ selección

  final Set<MediaSourceKind> selected = {MediaSourceKind.camera};
  final Set<String> otherSelected = {};
  List<OtherFolder> others = [];
  bool othersLoading = false;

  DateMode dateMode = DateMode.all;
  late int year;
  late int month;
  late DateTime day;

  VolumeScope volume = VolumeScope.all;
  MediaTypeFilter type = MediaTypeFilter.all;

  // --------------------------------------------------------- vista previa

  CopyPlan? preview;
  PlanEstimate? estimate;
  bool analyzing = false;
  String? previewError;
  int? freeBytes;
  int _generation = 0;
  Timer? _debounceTimer;
  Timer? _poller;
  bool _disposed = false;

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

  int get othersFiles => others.fold(0, (a, o) => a + o.files);
  int get othersBytes => others.fold(0, (a, o) => a + o.bytes);

  // -------------------------------------------------------------- arranque

  @override
  Future<void> init() async {
    destination = await settings.loadDestination();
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
    if (before != device!.status) await _onDeviceChanged();
    notifyListeners();
  }

  Future<void> _onDeviceChanged() async {
    _cache.invalidate();
    if (deviceReady) {
      unawaited(_loadOthers());
      _schedulePreview(immediate: true);
    } else {
      _generation++;
      preview = null;
      estimate = null;
      analyzing = false;
      previewError = null;
      others = [];
      otherSelected.clear();
    }
  }

  /// Vuelve a mirar el móvil desde cero.
  Future<void> refresh() async {
    _cache.invalidate();
    await _refreshDevice();
    if (deviceReady) {
      unawaited(_loadOthers());
      _schedulePreview(immediate: true);
    }
  }

  Future<void> _loadOthers() async {
    othersLoading = true;
    notifyListeners();
    try {
      final found = await _previewService.discoverOtherFolders();
      if (_disposed) return;
      others = found;
      otherSelected.removeWhere((p) => !found.any((o) => o.path == p));
    } catch (_) {
      others = [];
    } finally {
      othersLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  // -------------------------------------------------------- cambios del usuario

  void toggleSource(MediaSourceKind k, bool on) {
    on ? selected.add(k) : selected.remove(k);
    _changed();
  }

  void toggleOther(String path, bool on) {
    on ? otherSelected.add(path) : otherSelected.remove(path);
    _changed();
  }

  void setDateMode(DateMode m) {
    dateMode = m;
    _changed();
  }

  void setYear(int y) {
    year = y;
    _changed();
  }

  void setMonth(int m) {
    month = m;
    _changed();
  }

  void setDay(DateTime d) {
    day = d;
    _changed();
  }

  void setVolume(VolumeScope v) {
    volume = v;
    _changed();
  }

  void setType(MediaTypeFilter t) {
    type = t;
    _changed();
  }

  void _changed() {
    notifyListeners();
    _schedulePreview();
  }

  // ------------------------------------------------------------ vista previa

  void _schedulePreview({bool immediate = false}) {
    _debounceTimer?.cancel();
    final gen = ++_generation;
    if (!deviceReady || !hasSelection) {
      preview = null;
      estimate = null;
      analyzing = false;
      previewError = null;
      notifyListeners();
      return;
    }
    analyzing = true;
    previewError = null;
    notifyListeners();
    if (immediate || debounce == Duration.zero) {
      unawaited(_runPreview(gen));
    } else {
      _debounceTimer = Timer(debounce, () => _runPreview(gen));
    }
  }

  Future<void> _runPreview(int gen) async {
    try {
      final plan = await _previewService.scan(request);
      if (gen != _generation || _disposed) return;
      preview = plan;
      await _updateEstimate(gen);
    } on DeviceNotReady catch (e) {
      if (gen != _generation || _disposed) return;
      device = DeviceInfo(e.status);
      preview = null;
      estimate = null;
    } catch (e) {
      if (gen != _generation || _disposed) return;
      preview = null;
      estimate = null;
      previewError = 'No se ha podido mirar el móvil. Comprueba el cable y vuelve a intentarlo.';
    } finally {
      if (gen == _generation && !_disposed) {
        analyzing = false;
        notifyListeners();
      }
    }
  }

  Future<void> _updateEstimate(int gen) async {
    final plan = preview;
    final dest = destination;
    if (plan == null || dest == null) {
      estimate = null;
      freeBytes = null;
      return;
    }
    final est = await _previewService.estimate(plan, dest);
    final free = await freeSpace(dest);
    if (gen != _generation || _disposed) return;
    estimate = est;
    freeBytes = free;
  }

  @override
  Future<String?> chooseDestination() async {
    final r = await super.chooseDestination();
    if (r != null) {
      final gen = _generation;
      await _updateEstimate(gen);
      notifyListeners();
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
    if (!hasSelection) return 'Marca qué quieres copiar.';
    if (analyzing) return 'Mirando el móvil para contar los archivos…';
    if (previewError != null) return previewError;
    final plan = preview;
    if (plan == null) return 'Mirando el móvil para contar los archivos…';
    if (plan.files.isEmpty) return 'No hay archivos con esta selección. Prueba con otras fechas u opciones.';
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
    await start(request, operation: 'Copiando');
    _cache.invalidate();
    // Lo que se acaba de copiar ya no cuenta como pendiente.
    final gen = ++_generation;
    await _updateEstimate(gen);
    notifyListeners();
  }

  // ------------------------------------------------------- pantalla del móvil

  Future<void> openPhoneScreen() async {
    try {
      await launchPhoneScreen();
    } catch (e) {
      errorMessage = 'No se ha podido abrir la pantalla del móvil.';
      errorDetail = '$e';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _poller?.cancel();
    super.dispose();
  }
}
