import 'package:flutter/material.dart';

import '../../../../core/copy/copy_models.dart';
import '../../../../core/copy/format.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';
import '../texts.dart';

const _order = [
  MediaSourceKind.camera,
  MediaSourceKind.screenshots,
  MediaSourceKind.capcut,
  MediaSourceKind.whatsappReceived,
  MediaSourceKind.whatsappSent,
];

/// «Qué copiar»: cada origen con lo que hay (esté marcado o no) y,
/// plegadas, las otras carpetas con fotos.
class SourcePicker extends StatelessWidget {
  final HomeViewModel vm;
  const SourcePicker({super.key, required this.vm});

  String? _count(MediaSourceKind k) {
    final s = vm.summary[k];
    if (s == null) return vm.reading ? 'leyendo…' : null;
    if (s.files == 0) return 'no hay';
    return '${filesText(s.files)} · ${formatBytes(s.bytes)}';
  }

  String _description(MediaSourceKind k) {
    if (k == MediaSourceKind.capcut) {
      return vm.selected.contains(MediaSourceKind.camera)
          ? 'Ya incluidos en Cámara'
          : 'Vídeos exportados con CapCut';
    }
    return sourceDescription(k);
  }

  @override
  Widget build(BuildContext context) {
    return Section(
      title: 'Qué copiar',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final k in _order)
            OptionRow(
              title: sourceTitle(k),
              description: _description(k),
              trailing: _count(k),
              value: vm.selected.contains(k),
              onChanged: (v) => vm.toggleSource(k, v),
            ),
          if (vm.others.isNotEmpty) ...[
            const SizedBox(height: 4),
            OtherFolders(vm: vm),
          ],
        ],
      ),
    );
  }
}

class OtherFolders extends StatelessWidget {
  final HomeViewModel vm;
  const OtherFolders({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final chosen = vm.otherSelected.length;
    final summary = chosen == 0
        ? 'Hay ${vm.others.length} carpetas más con fotos o vídeos '
            '(${filesText(vm.othersFiles)} · ${formatBytes(vm.othersBytes)}). '
            'No se copian si no las marcas.'
        : '$chosen de ${vm.others.length} marcadas';
    return Disclosure(
      title: 'Otras carpetas',
      summary: summary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final o in vm.others)
            OptionRow(
              title: o.label.replaceAll(' - ', ' / '),
              description: o.volumeLabel,
              trailing: '${filesText(o.files)} · ${formatBytes(o.bytes)}',
              value: vm.otherSelected.contains(o.path),
              onChanged: (v) => vm.toggleOther(o.path, v),
            ),
        ],
      ),
    );
  }
}
