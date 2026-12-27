import 'dart:io';

import 'package:path/path.dart' as p;

import '../media/media_date.dart';

/// Mueve los archivos sueltos de [dir] a `año/MM - Mes/` (o `Sin fecha/`)
/// usando el lector único de fechas. Nunca sobrescribe: si el destino ya
/// existe, el archivo se guarda como `nombre (2).ext`.
class MonthOrganizer {
  MonthOrganizer._();

  /// Devuelve cuántos archivos movió.
  static Future<int> organize(String dir) async {
    final files = await Directory(dir)
        .list()
        .where((e) => e is File)
        .cast<File>()
        .toList();
    var moved = 0;
    for (final file in files) {
      final name = p.basename(file.path);
      if (name.startsWith('.')) continue; // temporales de una copia en curso
      final date = MediaDateParser.resolve(name, await file.lastModified());
      final folder = date.hasDate
          ? Directory(p.join(dir, date.yearFolder, date.monthFolder!))
          : Directory(p.join(dir, MediaDate.noDateFolder));
      await folder.create(recursive: true);
      await file.rename(_freeName(folder.path, name));
      moved++;
    }
    return moved;
  }

  static String _freeName(String folder, String name) {
    var target = p.join(folder, name);
    var n = 2;
    while (File(target).existsSync()) {
      final ext = p.extension(name);
      target = p.join(folder, '${name.substring(0, name.length - ext.length)} ($n)$ext');
      n++;
    }
    return target;
  }
}
