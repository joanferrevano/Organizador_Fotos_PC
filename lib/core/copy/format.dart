/// Formatos en español para tamaños y cantidades.
library;

/// `6,2 GB`, `512 KB`, `0 B`.
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  if (i == 0) return '$bytes B';
  final text = v.toStringAsFixed(v >= 100 ? 0 : 1).replaceAll('.', ',');
  return '${text.endsWith(',0') ? text.substring(0, text.length - 2) : text} ${units[i]}';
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
String filesText(int n) => '${formatCount(n)} ${n == 1 ? 'archivo' : 'archivos'}';
