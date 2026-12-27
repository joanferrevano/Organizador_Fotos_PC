import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:photo_organizer_pc/core/copy/month_organizer.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('org_'));
  tearDown(() => dir.deleteSync(recursive: true));

  File make(String rel, {DateTime? modified, List<int> data = const [1]}) {
    final f = File(p.join(dir.path, rel))..createSync(recursive: true);
    f.writeAsBytesSync(data);
    if (modified != null) f.setLastModifiedSync(modified);
    return f;
  }

  test('año/mes por nombre, por modificación y "Sin fecha"; nada se pierde', () async {
    make('lv_0_20260224111113.mp4');
    make('IMG-20260121-WA0001.jpg');
    make('a070b139.png', modified: DateTime(2026, 4, 7));
    make('sin_fecha.jpg', modified: DateTime(1990));
    final moved = await MonthOrganizer.organize(dir.path);
    expect(moved, 4);
    expect(File(p.join(dir.path, '2026', '02 - Febrero', 'lv_0_20260224111113.mp4')).existsSync(), isTrue);
    expect(File(p.join(dir.path, '2026', '01 - Enero', 'IMG-20260121-WA0001.jpg')).existsSync(), isTrue);
    expect(File(p.join(dir.path, '2026', '04 - Abril', 'a070b139.png')).existsSync(), isTrue);
    expect(File(p.join(dir.path, 'Sin fecha', 'sin_fecha.jpg')).existsSync(), isTrue);
  });

  test('nunca sobrescribe: si ya hay uno con ese nombre guarda los dos', () async {
    make(p.join('2026', '02 - Febrero', 'IMG_20260224_090000.jpg'), data: [9, 9]);
    make('IMG_20260224_090000.jpg', data: [1]);
    await MonthOrganizer.organize(dir.path);
    final folder = p.join(dir.path, '2026', '02 - Febrero');
    expect(File(p.join(folder, 'IMG_20260224_090000.jpg')).readAsBytesSync(), [9, 9]);
    expect(File(p.join(folder, 'IMG_20260224_090000 (2).jpg')).readAsBytesSync(), [1]);
  });

  test('no toca los temporales de una copia en curso', () async {
    make('.IMG_1.jpg.123.part');
    expect(await MonthOrganizer.organize(dir.path), 0);
    expect(File(p.join(dir.path, '.IMG_1.jpg.123.part')).existsSync(), isTrue);
  });
}
