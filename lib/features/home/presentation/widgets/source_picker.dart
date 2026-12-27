import 'package:flutter/material.dart';

import '../../../../core/copy/copy_models.dart';
import '../../../../core/copy/format.dart';
import '../../../../theme/app_theme.dart';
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

/// «Qué copiar»: las opciones y, plegadas, las otras carpetas con fotos.
class SourcePicker extends StatelessWidget {
  final HomeViewModel vm;
  const SourcePicker({super.key, required this.vm});

  String? _count(MediaSourceKind k) {
    final plan = vm.preview;
    if (plan == null || !vm.selected.contains(k)) return null;
    final n = plan.countOf(k);
    if (n == 0) return 'nada que copiar';
    return '${filesText(n)} · ${formatBytes(plan.bytesOf(k))}';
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
              description: sourceDescription(k),
              trailing: _count(k),
              value: vm.selected.contains(k),
              onChanged: (v) => vm.toggleSource(k, v),
            ),
          if (vm.others.isNotEmpty || vm.othersLoading) ...[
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
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final chosen = vm.otherSelected.length;
    final summary = vm.othersLoading && vm.others.isEmpty
        ? 'Buscando…'
        : chosen == 0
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
          if (vm.othersLoading)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Buscando más…', style: text.bodySmall?.copyWith(color: p.muted)),
            ),
        ],
      ),
    );
  }
}
