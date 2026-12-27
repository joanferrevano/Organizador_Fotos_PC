import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/ls_parser.dart';

void main() {
  test('lee archivos, carpetas y nombres con espacios', () {
    const out = 'total 2271308\r\n'
        '-rw-rw---- 1 u0_a252 media_rw 2212614 2026-05-28 13:19 IMG_20260528_131909.jpg\r\n'
        'drwxrws--- 2 u0_a252 media_rw 3452 2026-05-02 15:45 thumbnails\r\n'
        '-rw-rw---- 1 u0_a252 media_rw 148113 2026-01-03 11:01 Mi foto con espacios.jpg\r\n'
        'lrwxrwxrwx 1 root root 7 2026-12-23 07:27 sdcard0 -> /sdcard\r\n';
    final e = parseLsLong(out);
    expect(e.map((x) => x.name),
        ['IMG_20260528_131909.jpg', 'thumbnails', 'Mi foto con espacios.jpg']);
    expect(e[0].size, 2212614);
    expect(e[0].modified, DateTime(2026, 5, 28, 13, 19));
    expect(e[1].isDirectory, isTrue);
    expect(e[2].isDirectory, isFalse);
  });

  test('admite la variante sin número de enlaces (Android antiguo)', () {
    final e = parseLsLong(
        '-rw-rw---- root sdcard_rw 1000 2026-05-28 13:19 a.jpg\n');
    expect(e.single.name, 'a.jpg');
    expect(e.single.size, 1000);
  });

  test('ignora líneas de error y vacías', () {
    expect(parseLsLong('ls: /x: No such file or directory\n\n'), isEmpty);
  });

  test('shellQuote protege espacios y comillas simples', () {
    expect(shellQuote('/a/WhatsApp Images'), "'/a/WhatsApp Images'");
    expect(shellQuote("it's"), r"'it'\''s'");
  });
}
