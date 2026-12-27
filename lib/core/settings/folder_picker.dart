import 'package:file_selector/file_selector.dart';

/// Abre el selector de carpetas del sistema. Devuelve `null` si se cancela.
typedef FolderPicker = Future<String?> Function({String? initialDirectory});

Future<String?> systemFolderPicker({String? initialDirectory}) {
  return getDirectoryPath(
    initialDirectory: initialDirectory,
    confirmButtonText: 'Elegir esta carpeta',
  );
}
