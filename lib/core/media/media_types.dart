import 'package:path/path.dart' as p;

enum MediaTypeFilter { all, images, videos }

/// Extensiones de fotos y vídeos que la app copia. Una sola lista para todo.
class MediaTypes {
  static const images = {
    '.jpg', '.jpeg', '.png', '.heic', '.heif', '.webp', '.gif', '.dng', '.bmp'
  };
  static const videos = {
    '.mp4', '.mov', '.3gp', '.avi', '.mkv', '.webm', '.m4v', '.hevc'
  };

  static String _ext(String name) => p.extension(name).toLowerCase();

  static bool isImage(String name) => images.contains(_ext(name));
  static bool isVideo(String name) => videos.contains(_ext(name));
  static bool isMedia(String name) => isImage(name) || isVideo(name);

  static bool matches(String name, MediaTypeFilter filter) {
    switch (filter) {
      case MediaTypeFilter.all:
        return isMedia(name);
      case MediaTypeFilter.images:
        return isImage(name);
      case MediaTypeFilter.videos:
        return isVideo(name);
    }
  }

  /// Vídeo de CapCut guardado en DCIM/Camera: `lv_0_AAAAMMDDHHMMSS.mp4` o
  /// `lv_<id>_AAAAMMDDHHMMSS.mp4`. Se reconoce por el prefijo `lv_`.
  static bool isCapCut(String name) => name.toLowerCase().startsWith('lv_');
}
