/// ÚNICO sitio donde se leen fechas de archivos del móvil. Cámara, Capturas,
/// WhatsApp y CapCut usan este mismo lector.
///
/// Orden: 1) fecha del nombre, 2) fecha de modificación, 3) "Sin fecha".
/// Ningún archivo se descarta por no tener fecha.
library;

enum DateSource { name, modified, none }

class MediaDate {
  final DateTime? date;
  final DateSource source;

  const MediaDate(this.date, this.source);
  const MediaDate.none() : this(null, DateSource.none);

  bool get hasDate => date != null;

  static const _months = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto',
    'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
  ];

  static String monthName(int month) => _months[month - 1];

  /// Carpeta del año: `2026`, o `Sin fecha`.
  String get yearFolder => date == null ? noDateFolder : '${date!.year}';

  /// Carpeta del mes: `02 - Febrero`, o `null` si no hay fecha.
  String? get monthFolder => date == null
      ? null
      : '${date!.month.toString().padLeft(2, '0')} - ${monthName(date!.month)}';

  static const noDateFolder = 'Sin fecha';
}

class MediaDateParser {
  MediaDateParser._();

  // Se prueban en este orden; cada patrón con fecha imposible se ignora y
  // se sigue con el siguiente.
  static final List<RegExp> _patterns = [
    // 2026-02-21 · Screenshot_2026-02-21-02-46-44-123_app.jpg ·
    // 2026-04-13-101500123-5-concat-v.mp4
    RegExp(r'(?<!\d)(\d{4})-(\d{2})-(\d{2})'
        r'(?:[-_ T](\d{2})[-_.:]?(\d{2})[-_.:]?(\d{2}))?'),
    // lv_0_20260224153045.mp4 · lv_<id de 19 dígitos>_20260507091000.mp4
    // Fecha y hora PEGADAS, tras un "_" y pegadas al final del nombre
    // (la extensión es lo único que puede ir detrás). Así el id no cuela.
    RegExp(r'_(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(?!\d)'),
    // IMG_20260221_024644 · VID_… · PXL_20260221_024644123 · 20260221_024644
    RegExp(r'(?<!\d)(\d{4})(\d{2})(\d{2})[_-](\d{2})(\d{2})(\d{2})'),
    // IMG-20260121-WA0001.jpg
    RegExp(r'(?<!\d)(\d{4})(\d{2})(\d{2})-WA\d+'),
    // 20260221.jpg (solo fecha, 8 dígitos sueltos)
    RegExp(r'(?<!\d)(\d{4})(\d{2})(\d{2})(?!\d)'),
  ];

  /// Fecha (y hora si el nombre la trae) del nombre, o `null` si no hay una
  /// fecha válida. [now] solo se usa para descartar años absurdos.
  static DateTime? fromFileName(String name, {DateTime? now}) {
    final today = now ?? DateTime.now();
    for (final pattern in _patterns) {
      for (final m in pattern.allMatches(name)) {
        final y = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        final d = int.parse(m.group(3)!);
        if (y < 1990 || y > today.year + 1) continue;
        final date = DateTime(y, mo, d);
        if (date.year != y || date.month != mo || date.day != d) continue;

        if (m.groupCount >= 6 && m.group(4) != null) {
          final h = int.parse(m.group(4)!);
          final mi = int.parse(m.group(5)!);
          final s = int.parse(m.group(6)!);
          if (h < 24 && mi < 60 && s < 60) return DateTime(y, mo, d, h, mi, s);
        }
        return date; // fecha válida, sin hora (o con hora imposible)
      }
    }
    return null;
  }

  /// Una fecha de modificación solo vale si es creíble (no 1970 ni futura).
  static bool isPlausible(DateTime? modified, {DateTime? now}) {
    if (modified == null) return false;
    final today = now ?? DateTime.now();
    return modified.year >= 2000 &&
        modified.isBefore(today.add(const Duration(days: 1)));
  }

  /// Nombre → fecha de modificación → "Sin fecha".
  static MediaDate resolve(String name, DateTime? modified, {DateTime? now}) {
    final fromName = fromFileName(name, now: now);
    if (fromName != null) return MediaDate(fromName, DateSource.name);
    if (isPlausible(modified, now: now)) {
      return MediaDate(modified, DateSource.modified);
    }
    return const MediaDate.none();
  }
}

/// Filtro por fechas: todo, un año, un mes o un día.
class DateFilter {
  final int? year;
  final int? month;
  final int? day;

  const DateFilter.all() : year = null, month = null, day = null;
  const DateFilter.year(int this.year) : month = null, day = null;
  const DateFilter.month(int this.year, int this.month) : day = null;
  const DateFilter.day(int this.year, int this.month, int this.day);

  factory DateFilter.today({DateTime? now}) {
    final n = now ?? DateTime.now();
    return DateFilter.day(n.year, n.month, n.day);
  }

  bool get isAll => year == null;

  /// Los archivos "Sin fecha" solo entran cuando no se filtra.
  bool matches(MediaDate d) {
    if (isAll) return true;
    final date = d.date;
    if (date == null) return false;
    if (date.year != year) return false;
    if (month != null && date.month != month) return false;
    if (day != null && date.day != day) return false;
    return true;
  }

  @override
  String toString() => isAll
      ? 'todo'
      : [year, month, day].whereType<int>().map((e) => e.toString().padLeft(2, '0')).join('-');
}
