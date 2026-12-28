import 'adb_client.dart';

/// Lee la salida de `ls -l` del móvil (toybox/toolbox de Android).
///
/// Ejemplo: `-rw-rw---- 1 u0_a123 media_rw 1234567 2026-05-28 13:19 IMG 1.jpg`
/// Admite nombres con espacios y la variante sin número de enlaces.
List<RemoteEntry> parseLsLong(String output) {
  final entries = <RemoteEntry>[];
  for (final raw in output.split('\n')) {
    final line = raw.replaceAll('\r', '');
    final m = _lineRegex.firstMatch(line);
    if (m == null) continue;
    final type = m.group(1)!;
    if (type == 'l') continue; // enlaces simbólicos: no son archivos reales
    final name = m.group(8)!;
    if (name == '.' || name == '..') continue;
    entries.add(RemoteEntry(
      name: name,
      isDirectory: type == 'd',
      size: int.parse(m.group(2)!),
      modified: DateTime(
        int.parse(m.group(3)!),
        int.parse(m.group(4)!),
        int.parse(m.group(5)!),
        int.parse(m.group(6)!),
        int.parse(m.group(7)!),
      ),
    ));
  }
  return entries;
}

final _lineRegex = RegExp(
  r'^([-dlcbps])\S*\s+(?:\d+\s+)?\S+\s+\S+\s+(\d+)\s+'
  r'(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2})\s+(.+)$',
);

/// Entre comillas simples para el shell del móvil. Una ruta con espacios
/// (`WhatsApp Images`) viaja como un solo argumento.
String shellQuote(String value) => "'${value.replaceAll("'", r"'\''")}'";
