import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Ajustes que se recuerdan entre sesiones (por ahora, la carpeta de destino),
/// en un JSON en la carpeta de datos del usuario. Nunca dentro del proyecto.
class SettingsStore {
  final File file;

  SettingsStore({File? file}) : file = file ?? File(_defaultPath());

  static String _defaultPath() {
    final env = Platform.environment;
    if (Platform.isWindows) {
      final base = env['APPDATA'] ?? env['USERPROFILE'] ?? Directory.systemTemp.path;
      return p.join(base, 'Organizador_Fotos_PC', 'settings.json');
    }
    final base = env['XDG_CONFIG_HOME'] ??
        p.join(env['HOME'] ?? Directory.systemTemp.path, '.config');
    return p.join(base, 'organizador_fotos_pc', 'settings.json');
  }

  Future<Map<String, dynamic>> _read() async {
    try {
      if (!await file.exists()) return {};
      final data = jsonDecode(await file.readAsString());
      return data is Map<String, dynamic> ? data : {};
    } catch (_) {
      return {}; // archivo corrupto: se empieza de cero
    }
  }

  Future<String?> loadDestination() async {
    final v = (await _read())['destination'];
    return v is String && v.isNotEmpty ? v : null;
  }

  Future<void> saveDestination(String path) async {
    final data = await _read();
    data['destination'] = path;
    await file.parent.create(recursive: true);
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  }

  /// `system`, `light` o `dark`. Por defecto, el del sistema.
  Future<String> loadTheme() async {
    final v = (await _read())['theme'];
    return v == 'light' || v == 'dark' ? v as String : 'system';
  }

  Future<void> saveTheme(String value) async {
    final data = await _read();
    data['theme'] = value;
    await file.parent.create(recursive: true);
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  }
}
