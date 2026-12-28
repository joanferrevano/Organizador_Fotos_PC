import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/copy/copy_service.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';

import '../../support/fake_phone.dart';

void main() {
  const concierto = '${FakePhone.internal}/DCIM/Concierto de prueba';

  final requests = <String, CopyRequest>{
    'cámara': const CopyRequest(sources: {MediaSourceKind.camera}),
    'cámara+capcut': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut}),
    'solo capcut': const CopyRequest(sources: {MediaSourceKind.capcut}),
    'capturas': const CopyRequest(sources: {MediaSourceKind.screenshots}),
    'whatsapp': const CopyRequest(sources: {MediaSourceKind.whatsapp}),
    'todo': CopyRequest(sources: MediaSourceKind.values.toSet(), otherFolders: const {concierto, '${FakePhone.internal}/Download', '${FakePhone.sd}/Pictures/Album'}),
    'otra carpeta': const CopyRequest(sources: {MediaSourceKind.other}, otherFolders: {concierto}),
    'año 2026': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut}, dateFilter: DateFilter.year(2026)),
    'mes feb': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut, MediaSourceKind.whatsapp}, dateFilter: DateFilter.month(2026, 2)),
    'día': const CopyRequest(sources: {MediaSourceKind.camera}, dateFilter: DateFilter.day(2026, 2, 24)),
    'solo SD': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.whatsapp}, volume: VolumeScope.sd),
    'solo interna': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut, MediaSourceKind.screenshots}, volume: VolumeScope.internal),
    'solo vídeos': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.whatsapp}, type: MediaTypeFilter.videos),
    'solo fotos 2026-02': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut}, dateFilter: DateFilter.month(2026, 2), type: MediaTypeFilter.images),
  };

  test('se lee el móvil una sola vez y después filtrar no pregunta nada', () async {
    final adb = FakePhone.showcase().adb;
    final catalog = await CopyService(adb).loadCatalog();
    final calls = adb.listCalls;
    for (final r in requests.values) {
      catalog.plan(r);
      catalog.summary(r);
    }
    expect(adb.listCalls, calls);
  });

  test('resumen por origen: cuenta todos, marcados o no', () async {
    final catalog = await CopyService(FakePhone.standard().adb).loadCatalog();
    final s = catalog.summary(const CopyRequest(sources: {MediaSourceKind.camera}));
    expect(s[MediaSourceKind.camera]!.files, 6);
    expect(s[MediaSourceKind.capcut]!.files, 2);
    expect(s[MediaSourceKind.screenshots]!.files, 2);
    expect(s[MediaSourceKind.whatsapp]!.files, 2);
    final y = catalog.summary(const CopyRequest(sources: {}, dateFilter: DateFilter.month(2026, 2)));
    expect(y[MediaSourceKind.capcut]!.files, 1);
  });

  test('con filtros por fecha los números cambian (varios meses)', () async {
    final catalog = await CopyService(FakePhone.showcase().adb).loadCatalog();
    const cam = {MediaSourceKind.camera};
    final all = catalog.plan(const CopyRequest(sources: cam));
    final jan = catalog.plan(const CopyRequest(sources: cam, dateFilter: DateFilter.month(2026, 1)));
    final feb = catalog.plan(const CopyRequest(sources: cam, dateFilter: DateFilter.month(2026, 2)));
    final mar = catalog.plan(const CopyRequest(sources: cam, dateFilter: DateFilter.month(2026, 3)));
    expect(jan.files.length + feb.files.length + mar.files.length, all.files.length);
    expect({jan.files.length, feb.files.length, mar.files.length}.length, greaterThan(1));
    expect(mar.files.length, lessThan(all.files.length));
    final s = catalog.summary(const CopyRequest(sources: cam, dateFilter: DateFilter.month(2026, 2)));
    expect(s[MediaSourceKind.camera]!.files, feb.files.length);
  });
}
