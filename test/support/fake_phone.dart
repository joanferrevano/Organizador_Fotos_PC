import 'package:photo_organizer_pc/core/adb/adb_client.dart';

import 'fake_adb.dart';

/// Un móvil simulado con las carpetas típicas de Joan.
class FakePhone {
  static const internal = '/storage/emulated/0';
  static const sd = '/storage/ABCD-1234';
  static const wa = '$internal/Android/media/com.whatsapp/WhatsApp/Media';

  final FakeAdb adb;
  FakePhone(this.adb);

  void mkdir(String path) {
    if (adb.dirs.containsKey(path)) return;
    adb.dirs[path] = [];
    final i = path.lastIndexOf('/');
    if (i > 0) {
      final parent = path.substring(0, i);
      if (parent.length > 1) {
        mkdir(parent);
        adb.dirs[parent]!.add(RemoteEntry(name: path.substring(i + 1), isDirectory: true));
      }
    }
  }

  void file(String dir, String name, int size,
      {DateTime? modified, int fill = 7}) {
    mkdir(dir);
    adb.addFile(dir, name, List.filled(size, fill), modified: modified ?? DateTime(2026, 2, 21, 2, 46));
  }

  /// Rellena todo el móvil de ejemplo.
  static FakePhone standard() {
    final adb = FakeAdb()..volumes = ['ABCD-1234'];
    final p = FakePhone(adb);
    const cam = '$internal/DCIM/Camera';
    p.file(cam, 'IMG_20260221_024644.jpg', 100);
    p.file(cam, 'VID_20260221_030000.mp4', 200);
    p.file(cam, 'lv_0_20260224111113.mp4', 300);
    p.file(cam, 'lv_7635622004971949330_20260506180931.mp4', 400);
    p.file(cam, 'sin_fecha.jpg', 50, modified: DateTime(1990));
    p.file(cam, '.trashed-1-IMG_20260101_000000.jpg', 10);
    p.file(cam, 'notas.txt', 5);
    p.mkdir('$cam/thumbnails');
    p.file('$sd/DCIM/Camera', 'IMG_20260222_100000.jpg', 120);
    p.file('$internal/DCIM/Screenshots', 'IMG_20260707_144256.jpg', 60);
    p.file('$internal/DCIM/Screenshots', 'Screenshot_2026-07-08-10-00-00-000_app.jpg', 70);
    p.file('$wa/WhatsApp Images', 'IMG-20260121-WA0001.jpg', 11);
    p.file('$wa/WhatsApp Images/Private', 'IMG-20260122-WA0002.jpg', 12);
    p.file('$wa/WhatsApp Images/Sent', 'IMG-20260123-WA0003.jpg', 13);
    p.file('$wa/WhatsApp Video', 'VID-20260124-WA0004.mp4', 14);
    p.file('$wa/WhatsApp Video/Sent', 'VID-20260125-WA0005.mp4', 15);
    for (var i = 0; i < 3; i++) {
      p.file('$wa/WhatsApp Stickers', 'sticker$i.webp', 4);
    }
    final aug = DateTime(2026, 8, 28, 17, 49);
    p.file('$internal/DCIM/The Weeknd Concierto', 'IMG_1575.JPG', 80, modified: aug);
    p.file('$internal/DCIM/The Weeknd Concierto', 'IMG_1576.JPG', 81, modified: aug);
    p.file('$internal/Download', 'cartel.jpg', 30, modified: aug);
    p.file('$internal/Download', 'factura.pdf', 30);
    p.file('$sd/Pictures/Album', 'a.png', 22, modified: aug);
    // No deben aparecer como "otras carpetas":
    p.file('$internal/Android/media/com.otra.app/files', 'x.jpg', 9);
    return p;
  }
}
