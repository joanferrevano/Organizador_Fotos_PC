/// Formatos en español para tamaños y cantidades.
library;

/// Espacio que no se parte: el número y la unidad nunca quedan en líneas distintas.
const nbsp = '\u00A0';

/// `6,2 GB`, `512 KB`, `0 B` (con espacio duro entre el número y la unidad).
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  if (i == 0) return '$bytes${nbsp}B';
  final text = v.toStringAsFixed(v >= 100 ? 0 : 1).replaceAll('.', ',');
  return '${text.endsWith(',0') ? text.substring(0, text.length - 2) : text}$nbsp${units[i]}';
}

/// `1.234` (punto de millares desde 1.000).
String formatCount(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}$b';
}

/// `1 archivo`, `419 archivos`.
String filesText(int n) => '${formatCount(n)}$nbsp${n == 1 ? 'archivo' : 'archivos'}';

/// "unos 12 minutos", "menos de un minuto", "unas 2 horas y 5 minutos".
String remainingText(Duration d) {
  final secs = d.inSeconds;
  if (secs < 45) return 'menos de un minuto';
  final mins = (secs / 60).round();
  if (mins < 60) return 'unos $mins ${mins == 1 ? 'minuto' : 'minutos'}';
  final h = mins ~/ 60, m = mins % 60;
  final hs = h == 1 ? '1 hora' : '$h horas';
  if (m == 0) return 'unas $hs';
  return 'unas $hs y $m ${m == 1 ? 'minuto' : 'minutos'}';
}
