import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/adb/adb_client.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/core/media/media_selector.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';

RemoteEntry f(String n, {DateTime? m, bool dir = false}) =>
    RemoteEntry(name: n, isDirectory: dir, size: 1, modified: m);

void main() {
  final entries = [
    f('lv_0_20260224111113.mp4'),
    f('IMG_20260224_090000.jpg'),
    f('a070b139.png', m: DateTime(2026, 2, 24, 8)), // sin fecha en el nombre: usa modificación
    f('sin_fecha.jpg', m: DateTime(1970)), // sin ninguna fecha válida
    f('.trashed-123-IMG_20260224_090000.jpg'), // oculto
    f('notas.txt'),
    f('thumbnails', dir: true),
    f('Screenshot_2026-02-24-10-00-00-000_app.jpg'),
  ];

  test('día: usa nombre, y modificación si el nombre no trae fecha', () {
    expect(MediaSelector.names(entries, const DateFilter.day(2026, 2, 24)), [
      'lv_0_20260224111113.mp4',
      'IMG_20260224_090000.jpg',
      'a070b139.png',
      'Screenshot_2026-02-24-10-00-00-000_app.jpg',
    ]);
  });

  test('sin filtro entra todo lo multimedia, incluido "Sin fecha"', () {
    final all = MediaSelector.names(entries, const DateFilter.all());
    expect(all, contains('sin_fecha.jpg'));
    expect(all, isNot(contains('notas.txt')));
    expect(all, isNot(contains('thumbnails')));
    expect(all, isNot(contains('.trashed-123-IMG_20260224_090000.jpg')));
  });

  test('con filtro, "Sin fecha" no entra', () {
    expect(MediaSelector.names(entries, const DateFilter.year(2026)),
        isNot(contains('sin_fecha.jpg')));
  });

  test('solo vídeos / solo imágenes', () {
    expect(
        MediaSelector.names(entries, const DateFilter.all(), type: MediaTypeFilter.videos),
        ['lv_0_20260224111113.mp4']);
  });
}
