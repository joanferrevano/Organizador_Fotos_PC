import 'package:flutter/material.dart';

import '../../../../core/copy/format.dart';
import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';

/// Barra de abajo: dónde se guarda (carpeta, espacio libre, «Cambiar») y el
/// botón principal, que dice lo que va a hacer. Sin carpeta, el botón es
/// «Elegir carpeta».
class CopyBar extends StatelessWidget {
  final HomeViewModel vm;
  const CopyBar({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final dest = vm.destination;
    final free = vm.freeBytes;
    final reason = vm.blockReason;
    final already = vm.estimate?.alreadyThereFiles ?? 0;
    // Con carpeta pendiente, el botón ya lo explica: no se repite.
    final note = dest == null
        ? null
        : reason ??
            (already > 0
                ? '${filesText(already)} ya están en la carpeta y se saltan.'
                : null);

    final destination = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            FirstLine(style: text.bodyMedium, child: Icon(Icons.folder_outlined, size: scaledSize(context, 18), color: p.muted)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                dest ?? 'Todavía no has elegido dónde guardar las copias',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(color: dest == null ? p.muted : p.text),
              ),
            ),
            if (dest != null) ...[
              const SizedBox(width: 4),
              TextButton(
                onPressed: vm.isBusy ? null : vm.chooseDestination,
                child: const Text('Cambiar'),
              ),
            ],
          ],
        ),
        if (dest != null && free != null)
          Padding(
            padding: EdgeInsets.only(left: scaledSize(context, 26)),
            child: Text('Quedan ${formatBytes(free)} libres · se ordenan por año y mes',
                style: text.bodySmall),
          )
        else if (dest == null)
          Padding(
            padding: EdgeInsets.only(left: scaledSize(context, 26)),
            child: Text('Se ordenarán solas por año y mes.', style: text.bodySmall),
          ),
        if (note != null)
          Padding(
            padding: EdgeInsets.only(left: scaledSize(context, 26), top: 2),
            child: Text(note,
                style: text.bodySmall?.copyWith(
                    color: reason == null ? p.muted : p.text,
                    fontWeight: reason == null ? FontWeight.w400 : FontWeight.w500)),
          ),
      ],
    );

    final button = dest == null
        ? FilledButton.icon(
            onPressed: vm.isBusy ? null : vm.chooseDestination,
            icon: Icon(Icons.folder_open_outlined, size: scaledSize(context, 18)),
            label: const Text('Elegir carpeta'),
          )
        : FilledButton(
            onPressed: vm.canCopy ? vm.copyNow : null,
            child: Text(vm.copyLabel),
          );

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 3,
            child: vm.reading ? const LinearProgressIndicator(minHeight: 3) : null,
          ),
          CenteredContent(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: LayoutBuilder(builder: (context, c) {
                if (c.maxWidth < 640) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [destination, const SizedBox(height: 10), button],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: destination),
                    const SizedBox(width: 20),
                    button,
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}
