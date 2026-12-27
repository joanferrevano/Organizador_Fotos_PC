import 'package:flutter/material.dart';

import '../../../../core/copy/copy_models.dart';
import '../../../../core/media/media_types.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';

/// «Más opciones»: de dónde y qué tipo. Plegado por defecto.
class AdvancedSection extends StatelessWidget {
  final HomeViewModel vm;
  const AdvancedSection({super.key, required this.vm});

  static const _volumes = {
    VolumeScope.all: 'Memoria interna y tarjeta SD',
    VolumeScope.internal: 'Solo la memoria interna',
    VolumeScope.sd: 'Solo la tarjeta SD',
  };
  static const _types = {
    MediaTypeFilter.all: 'Fotos y vídeos',
    MediaTypeFilter.images: 'Solo fotos',
    MediaTypeFilter.videos: 'Solo vídeos',
  };

  String get _summary {
    final parts = <String>[];
    if (vm.volume != VolumeScope.all) parts.add(_volumes[vm.volume]!);
    if (vm.type != MediaTypeFilter.all) parts.add(_types[vm.type]!);
    return parts.isEmpty ? 'Todo el móvil, fotos y vídeos' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Disclosure(
        title: 'Más opciones',
        summary: _summary,
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 4),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              AppSelect<VolumeScope>(
                label: 'De dónde',
                value: vm.volume,
                items: [
                  for (final e in _volumes.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => v == null ? null : vm.setVolume(v),
              ),
              AppSelect<MediaTypeFilter>(
                label: 'Qué tipo',
                value: vm.type,
                items: [
                  for (final e in _types.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => v == null ? null : vm.setType(v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
