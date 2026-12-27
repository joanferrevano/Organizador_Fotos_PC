import 'package:flutter_test/flutter_test.dart';
import 'package:photo_organizer_pc/core/copy/copy_models.dart';
import 'package:photo_organizer_pc/core/copy/copy_service.dart';
import 'package:photo_organizer_pc/core/media/media_date.dart';
import 'package:photo_organizer_pc/core/media/media_types.dart';

import '../../support/fake_phone.dart';

void main() {
  const concierto = '${FakePhone.internal}/DCIM/The Weeknd Concierto';

  final requests = <String, CopyRequest>{
    'cámara': const CopyRequest(sources: {MediaSourceKind.camera}),
    'cámara+capcut': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut}),
    'solo capcut': const CopyRequest(sources: {MediaSourceKind.capcut}),
    'capturas': const CopyRequest(sources: {MediaSourceKind.screenshots}),
    'whatsapp recibidos': const CopyRequest(sources: {MediaSourceKind.whatsappReceived}),
    'whatsapp enviados': const CopyRequest(sources: {MediaSourceKind.whatsappSent}),
    'todo': CopyRequest(sources: MediaSourceKind.values.toSet(), otherFolders: const {concierto, '${FakePhone.internal}/Download', '${FakePhone.sd}/Pictures/Album'}),
    'otra carpeta': const CopyRequest(sources: {MediaSourceKind.other}, otherFolders: {concierto}),
    'año 2026': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut}, dateFilter: DateFilter.year(2026)),
    'mes feb': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut, MediaSourceKind.whatsappReceived}, dateFilter: DateFilter.month(2026, 2)),
    'día': const CopyRequest(sources: {MediaSourceKind.camera}, dateFilter: DateFilter.day(2026, 2, 24)),
    'solo SD': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.whatsappReceived}, volume: VolumeScope.sd),
    'solo interna': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.capcut, MediaSourceKind.screenshots}, volume: VolumeScope.internal),
    'solo vídeos': const CopyRequest(sources: {MediaSourceKind.camera, MediaSourceKind.whatsappReceived}, type: MediaTypeFilter.videos),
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
    expect(s[MediaSourceKind.whatsappReceived]!.files, 3);
    expect(s[MediaSourceKind.whatsappSent]!.files, 2);
    final y = catalog.summary(const CopyRequest(sources: {}, dateFilter: DateFilter.month(2026, 2)));
    expect(y[MediaSourceKind.capcut]!.files, 1);
  });

  test('WhatsApp: GIFs animados (recibidos y enviados) y notas de vídeo también se copian', () async {
    final phone = FakePhone.standard();
    phone.file('${FakePhone.wa}/WhatsApp Animated Gifs', 'VID-20260126-WA0006.mp4', 16);
    phone.file('${FakePhone.wa}/WhatsApp Animated Gifs/Private', 'VID-20260126-WA0007.mp4', 16);
    phone.file('${FakePhone.wa}/WhatsApp Animated Gifs/Sent', 'VID-20260127-WA0008.mp4', 16);
    phone.file('${FakePhone.wa}/WhatsApp Video Notes/202604', 'VID-20260128-WA0009.mp4', 16);
    phone.file('${FakePhone.wa}/WhatsApp Video Notes/202606', 'VID-20260129-WA0010.mp4', 16);
    final catalog = await CopyService(phone.adb).loadCatalog();
    final rec = catalog.plan(const CopyRequest(sources: {MediaSourceKind.whatsappReceived}));
    final names = rec.files.map((f) => f.name).toSet();
    expect(names, containsAll(['VID-20260126-WA0006.mp4', 'VID-20260126-WA0007.mp4',
      'VID-20260128-WA0009.mp4', 'VID-20260129-WA0010.mp4']));
    final sent = catalog.plan(const CopyRequest(sources: {MediaSourceKind.whatsappSent}));
    expect(sent.files.map((f) => f.name), contains('VID-20260127-WA0008.mp4'));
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
