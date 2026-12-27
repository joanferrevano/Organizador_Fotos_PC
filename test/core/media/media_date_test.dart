import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';

final _now = DateTime(2026, 12, 27);
DateTime? parse(String n) => MediaDateParser.fromFileName(n, now: _now);

void main() {
  group('fecha del nombre', () {
    test('lv_0_AAAAMMDDHHMMSS (fecha pegada a la hora)', () {
      expect(parse('lv_0_20260224111113.mp4'), DateTime(2026, 2, 24, 11, 11, 13));
    });
    test('lv_<id de 19 dígitos>_AAAAMMDDHHMMSS: la fecha se ancla al final', () {
      expect(parse('lv_7635622004971949330_20260506180931.mp4'),
          DateTime(2026, 5, 6, 18, 9, 31));
      expect(parse('lv_6907651080214105346_20260510004458.mp4'),
          DateTime(2026, 5, 10, 0, 44, 58));
      expect(parse('lv_7633456186754452757_20260507084429.mp4'),
          DateTime(2026, 5, 7, 8, 44, 29));
    });
    test('VID_20260221_024644.mp4', () {
      expect(parse('VID_20260221_024644.mp4'), DateTime(2026, 2, 21, 2, 46, 44));
    });
    test('IMG_20260221_024644.jpg', () {
      expect(parse('IMG_20260221_024644.jpg'), DateTime(2026, 2, 21, 2, 46, 44));
    });
    test('IMG-20260121-WA0001.jpg (solo fecha)', () {
      expect(parse('IMG-20260121-WA0001.jpg'), DateTime(2026, 1, 21));
      expect(parse('VID-20260110-WA0006.mp4'), DateTime(2026, 1, 10));
    });
    test('PXL_20260221_024644123.jpg (con milisegundos)', () {
      expect(parse('PXL_20260221_024644123.jpg'), DateTime(2026, 2, 21, 2, 46, 44));
    });
    test('Screenshot_2026-02-21-02-46-44-123_app.jpg', () {
      expect(parse('Screenshot_2026-02-21-02-46-44-123_app.jpg'),
          DateTime(2026, 2, 21, 2, 46, 44));
    });
    test('2026-04-13-182023007-8-concat-v.mp4', () {
      expect(parse('2026-04-13-182023007-8-concat-v.mp4'),
          DateTime(2026, 4, 13, 18, 20, 23));
    });
    test('IMG_… dentro de una carpeta de capturas se lee igual', () {
      expect(parse('IMG_20260707_144256.jpg'), DateTime(2026, 7, 7, 14, 42, 56));
    });
    test('otros prefijos y mayúsculas/minúsculas', () {
      expect(parse('PANO_20260101_101010.jpg'), DateTime(2026, 1, 1, 10, 10, 10));
      expect(parse('img_20260101_101010.jpg'), DateTime(2026, 1, 1, 10, 10, 10));
      expect(parse('20260315_223000.jpg'), DateTime(2026, 3, 15, 22, 30));
    });
  });

  group('sin fecha válida en el nombre', () {
    test('nombre sin fecha', () {
      expect(parse('a070b1393b3e93fa9d52209742dd9150.png'), isNull);
      expect(parse('foto_cumple.jpg'), isNull);
    });
    test('fecha imposible', () {
      expect(parse('IMG_20261345_101010.jpg'), isNull); // mes 13, día 45
      expect(parse('IMG_20260230_101010.jpg'), isNull); // 30 de febrero
      expect(parse('lv_0_20261301111113.mp4'), isNull);
      expect(parse('IMG_18500101_101010.jpg'), isNull); // año absurdo
      expect(parse('IMG-20990101-WA0001.jpg'), isNull); // en el futuro lejano
    });
    test('el id largo de lv_ nunca se toma por una fecha', () {
      expect(parse('lv_7635622004971949330.mp4'), isNull);
    });
    test('hora imposible: conserva la fecha, sin hora', () {
      expect(parse('IMG_20260221_996644.jpg'), DateTime(2026, 2, 21));
    });
  });

  group('resolve: nombre → modificación → Sin fecha', () {
    final modified = DateTime(2026, 4, 7, 21, 58);

    test('el nombre manda', () {
      final r = MediaDateParser.resolve('lv_0_20260224111113.mp4', modified, now: _now);
      expect(r.source, DateSource.name);
      expect(r.date, DateTime(2026, 2, 24, 11, 11, 13));
      expect(r.yearFolder, '2026');
      expect(r.monthFolder, '02 - Febrero');
    });
    test('sin fecha en el nombre usa la de modificación', () {
      final r = MediaDateParser.resolve('a070b139.png', modified, now: _now);
      expect(r.source, DateSource.modified);
      expect(r.date, modified);
    });
    test('con fecha imposible en el nombre también usa la de modificación', () {
      final r = MediaDateParser.resolve('IMG_20261345_101010.jpg', modified, now: _now);
      expect(r.source, DateSource.modified);
    });
    test('modificación absurda (1970 o futura) → Sin fecha', () {
      for (final bad in [DateTime(1970), DateTime(2031, 1, 1), null]) {
        final r = MediaDateParser.resolve('foto.jpg', bad, now: _now);
        expect(r.source, DateSource.none);
        expect(r.hasDate, isFalse);
        expect(r.yearFolder, 'Sin fecha');
        expect(r.monthFolder, isNull);
      }
    });
  });

  group('filtro por día, mes y año con los vídeos de CapCut', () {
    final names = [
      'lv_0_20260224111113.mp4',
      'lv_7633456186754452757_20260507084429.mp4',
      'lv_7633456186754452757_20260507085316.mp4',
      'lv_0_20261009193940.mp4',
      'VID_20260224_090000.mp4',
    ];
    List<String> filter(DateFilter f) => names
        .where((n) => f.matches(MediaDateParser.resolve(n, null, now: _now)))
        .toList();

    test('día', () {
      expect(filter(const DateFilter.day(2026, 2, 24)),
          ['lv_0_20260224111113.mp4', 'VID_20260224_090000.mp4']);
      expect(filter(const DateFilter.day(2026, 5, 7)).length, 2);
      expect(filter(const DateFilter.day(2026, 5, 8)), isEmpty);
    });
    test('mes', () {
      expect(filter(const DateFilter.month(2026, 5)).length, 2);
      expect(filter(const DateFilter.month(2026, 10)), ['lv_0_20261009193940.mp4']);
    });
    test('año', () {
      expect(filter(const DateFilter.year(2026)).length, 5);
      expect(filter(const DateFilter.year(2025)), isEmpty);
    });
    test('hoy', () {
      expect(DateFilter.today(now: DateTime(2026, 2, 24)).matches(
          MediaDateParser.resolve('lv_0_20260224111113.mp4', null, now: _now)), isTrue);
    });
    test('"Sin fecha" solo entra cuando no se filtra', () {
      const none = MediaDate.none();
      expect(const DateFilter.all().matches(none), isTrue);
      expect(const DateFilter.year(2026).matches(none), isFalse);
    });
  });

  test('tipos de archivo: CapCut y extensiones', () {
    expect(MediaTypes.isCapCut('lv_0_20260224111113.mp4'), isTrue);
    expect(MediaTypes.isCapCut('VID_20260224_111113.mp4'), isFalse);
    expect(MediaTypes.isVideo('x.MP4'), isTrue);
    expect(MediaTypes.isImage('x.JPG'), isTrue);
    expect(MediaTypes.isMedia('.nomedia'), isFalse);
    expect(MediaTypes.matches('x.mp4', MediaTypeFilter.images), isFalse);
  });
}
