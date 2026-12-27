import 'package:flutter/material.dart';

import '../../../../core/copy/format.dart';
import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';

/// «Dónde guardar»: la carpeta elegida (se recuerda) y el botón para cambiarla.
class DestinationSection extends StatelessWidget {
  final HomeViewModel vm;
  const DestinationSection({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final dest = vm.destination;
    final free = vm.freeBytes;
    return Section(
      title: 'Dónde guardar',
      hint: 'Las copias se ordenan solas por año y mes.',
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dest ?? 'Todavía no has elegido una carpeta',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(
                      color: dest == null ? p.muted : p.text),
                ),
                if (dest != null && free != null)
                  Text('Quedan ${formatBytes(free)} libres en ese disco',
                      style: text.bodySmall),
              ],
            ),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: Text(dest == null ? 'Elegir carpeta' : 'Cambiar'),
            onPressed: vm.isBusy ? null : vm.chooseDestination,
          ),
        ],
      ),
    );
  }
}
