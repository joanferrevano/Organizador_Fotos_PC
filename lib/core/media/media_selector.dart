import '../adb/adb_client.dart';
import 'media_date.dart';
import 'media_types.dart';

/// Elige, de un listado del móvil, los archivos que toca copiar. Es la misma
/// regla para Cámara, Capturas, WhatsApp y CapCut: foto o vídeo + fecha del
/// lector único ([MediaDateParser]). Las carpetas se identifican por dónde
/// están, nunca por el nombre del archivo.
class MediaSelector {
  MediaSelector._();

  static bool isHidden(String name) => name.startsWith('.');

  static List<String> names(
    List<RemoteEntry> entries,
    DateFilter filter, {
    MediaTypeFilter type = MediaTypeFilter.all,
  }) {
    return [
      for (final e in entries)
        if (!e.isDirectory &&
            !isHidden(e.name) &&
            MediaTypes.matches(e.name, type) &&
            filter.matches(MediaDateParser.resolve(e.name, e.modified)))
          e.name
    ];
  }
}
