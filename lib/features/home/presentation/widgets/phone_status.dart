import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';
import '../texts.dart';

/// Estado del móvil, siempre visible arriba: punto y texto a la izquierda,
/// acciones a la derecha.
class PhoneStatus extends StatelessWidget {
  final HomeViewModel vm;
  const PhoneStatus({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final d = vm.device;
    final t = deviceTexts(d);
    final ready = d?.isReady ?? false;
    final searching = d == null;
    final color = ready ? p.ok : (searching ? p.muted : p.warning);
    final detail = ready
        ? (vm.reading ? 'Leyendo el móvil… solo la primera vez' : t.detail)
        : '';

    final actions = <Widget>[
      if (ready) ...[
        TextButton.icon(
          onPressed: vm.isBusy || vm.reading ? null : vm.refresh,
          icon: Icon(Icons.refresh, size: scaledSize(context, 18)),
          label: const Text('Actualizar'),
        ),
        TextButton.icon(
          onPressed: vm.isBusy ? null : vm.openPhoneScreen,
          icon: Icon(Icons.smartphone, size: scaledSize(context, 18)),
          label: const Text('Ver la pantalla del móvil'),
        ),
      ] else if (!searching)
        OutlinedButton(onPressed: vm.refresh, child: const Text('Buscar otra vez')),
    ];

    final status = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FirstLine(
          style: text.titleMedium,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t.title, style: text.titleMedium),
              if (detail.isNotEmpty) Text(detail, style: text.bodySmall),
            ],
          ),
        ),
      ],
    );
    final buttons = Row(mainAxisSize: MainAxisSize.min, children: actions);

    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: LayoutBuilder(builder: (context, c) {
          if (c.maxWidth < 620) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [status, const SizedBox(height: 4), buttons],
            );
          }
          // Los botones van pegados al extremo derecho de la franja.
          return Row(
            children: [
              Expanded(child: status),
              const SizedBox(width: 12),
              buttons,
            ],
          );
        }),
      ),
    );
  }
}
