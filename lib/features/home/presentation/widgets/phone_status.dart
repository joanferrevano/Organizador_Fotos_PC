import 'package:flutter/material.dart';

import '../../../../core/adb/adb_client.dart';
import '../../../../theme/app_theme.dart';
import '../home_view_model.dart';
import '../texts.dart';

/// Estado del móvil: siempre visible arriba.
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

    final actions = <Widget>[
      if (ready)
        TextButton.icon(
          onPressed: vm.isBusy ? null : vm.openPhoneScreen,
          icon: const Icon(Icons.smartphone, size: 18),
          label: const Text('Ver la pantalla del móvil'),
        )
      else if (!searching)
        OutlinedButton(onPressed: vm.refresh, child: const Text('Buscar otra vez')),
    ];

    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5, right: 12),
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
            Expanded(
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t.title, style: text.titleMedium),
                      if (t.detail.isNotEmpty)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Text(t.detail, style: text.bodySmall),
                        ),
                    ],
                  ),
                  ...actions,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool deviceNeedsAttention(DeviceInfo? d) => d != null && !d.isReady;
