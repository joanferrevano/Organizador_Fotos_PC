import 'package:photo_organizer_pc/core/adb/adb_client.dart';

import 'fake_adb.dart';

/// Un móvil simulado con las carpetas habituales de un Android.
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

  /// Entrada con tamaño declarado pero sin contenido (solo para MIRAR, no copiar).
  void big(String dir, String name, int size, {DateTime? modified}) {
    mkdir(dir);
    adb.dirs[dir]!.add(RemoteEntry(
        name: name,
        isDirectory: false,
        size: size,
        modified: modified ?? DateTime(2026, 2, 21, 2, 46)));
  }

  /// Un móvil «de escaparate» con datos inventados y tamaños realistas.
  static FakePhone showcase() {
    final adb = FakeAdb()
      ..volumes = ['ABCD-1234']
      ..device = const DeviceInfo(DeviceStatus.ready, serial: 'DEMO', model: 'Teléfono de ejemplo');
    final p = FakePhone(adb);
    const mb = 1024 * 1024;
    // Datos repartidos entre enero, febrero y marzo de 2026 para que los
    // filtros por fecha cambien los números.
    String m2(int n) => n.toString().padLeft(2, '0');
    for (var i = 0; i < 380; i++) {
      final mm = m2(1 + i % 3), dd = m2(1 + i % 28);
      p.big('${FakePhone.sd}/DCIM/Camera', 'IMG_2026$mm${dd}_1${i % 10}${i ~/ 10 % 6}000_$i.jpg', 4 * mb + i * 20000);
    }
    for (var i = 0; i < 39; i++) {
      p.big('${FakePhone.sd}/DCIM/Camera', 'VID_2026${m2(1 + i % 3)}12_10${m2(i)}00.mp4', 120 * mb + i * mb);
    }
    for (var i = 0; i < 6; i++) {
      p.big('${FakePhone.internal}/DCIM/Camera', 'lv_0_2026${m2(1 + i % 3)}${10 + i}120000.mp4', 60 * mb);
    }
    for (var i = 0; i < 48; i++) {
      p.big('${FakePhone.internal}/DCIM/Screenshots', 'Screenshot_2026-${m2(1 + i % 3)}-${m2(1 + i % 28)}-10-00-00-000_app$i.jpg', 300000);
    }
    for (var i = 0; i < 420; i++) {
      p.big('${FakePhone.wa}/WhatsApp Images', 'IMG-2026${m2(1 + i % 3)}${m2(1 + i % 28)}-WA${i.toString().padLeft(4, '0')}.jpg', 180000 + i * 100);
    }
    for (var i = 0; i < 30; i++) {
      p.big('${FakePhone.wa}/WhatsApp Video', 'VID-2026${m2(1 + i % 3)}15-WA${i.toString().padLeft(4, '0')}.mp4', 9 * mb);
    }
    for (var i = 0; i < 120; i++) {
      p.big('${FakePhone.wa}/WhatsApp Images/Sent', 'IMG-2026${m2(1 + i % 3)}20-WA${i.toString().padLeft(4, '0')}.jpg', 150000);
    }
    for (var i = 0; i < 90; i++) {
      p.big('${FakePhone.wa}/WhatsApp Stickers', 'STK-20260101-WA$i.webp', 40000);
    }
    for (var i = 0; i < 23; i++) {
      p.big('${FakePhone.internal}/DCIM/Camera', '.trashed-1799529959-IMG_20260301_00$i.jpg', 3 * mb);
    }
    for (var i = 0; i < 50; i++) {
      p.big('${FakePhone.sd}/DCIM/Concierto de ejemplo', 'IMG_$i.JPG', 13 * mb, modified: DateTime(2026, 3, 28, 17, 49));
    }
    for (var i = 0; i < 25; i++) {
      p.big('${FakePhone.internal}/Pictures', 'foto_$i.jpg', 800000, modified: DateTime(2026, 2, 3));
    }
    for (var i = 0; i < 35; i++) {
      p.big('${FakePhone.internal}/Download', 'descarga_$i.jpg', 5 * mb, modified: DateTime(2026, 1, 9));
    }
    return p;
  }
}
