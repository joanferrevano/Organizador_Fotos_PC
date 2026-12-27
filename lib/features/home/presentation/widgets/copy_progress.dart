import 'package:flutter/material.dart';

import '../../../../core/copy/format.dart';
import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';

/// Barra de abajo mientras se copia: progreso real por tamaño, archivos,
/// tiempo restante aproximado, archivo actual y «Cancelar».
class CopyProgressBar extends StatelessWidget {
  final HomeViewModel vm;
  const CopyProgressBar({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final pr = vm.progress;
    final cancelling = vm.isCancelling;
    final remaining = vm.remainingEstimate;

    final String line;
    if (pr == null) {
      line = 'Preparando la copia…';
    } else {
      line = [
        '${formatCount(pr.index)} de ${filesText(pr.total)}',
        '${formatBytes(pr.bytesDone)} de ${formatBytes(pr.bytesTotal)}',
        cancelling
            ? 'cancelando…'
            : (remaining == null ? 'calculando el tiempo…' : 'faltan $remaining'),
      ].join(' · ');
    }
    final title = cancelling ? 'Cancelando…' : 'Copiando';
    final detail = cancelling
        ? 'Se termina el archivo en curso. Lo que ya está copiado se conserva.'
        : (pr == null ? '' : 'Ahora: ${pr.fileName}');

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: CenteredContent(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title, style: text.titleMedium)),
                    OutlinedButton(
                      onPressed: cancelling ? null : vm.cancel,
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: pr?.fraction,
                    semanticsLabel: 'Progreso de la copia',
                    semanticsValue:
                        pr == null ? null : '${(pr.fraction * 100).round()}',
                  ),
                ),
                const SizedBox(height: 8),
                Text(line, style: text.bodyMedium),
                if (detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
