import 'package:flutter/material.dart';

import '../../../../core/copy/copy_models.dart';
import '../../../../core/copy/format.dart';
import '../../../../core/copy/safe_copier.dart';
import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';

/// Qué ha pasado con la copia: terminada, cancelada, móvil desconectado o un
/// problema del disco. Con lo que se puede hacer a continuación.
class ResultPanel extends StatelessWidget {
  final HomeViewModel vm;
  const ResultPanel({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final r = vm.report!;
    final p = context.palette;
    final text = Theme.of(context).textTheme;

    final good = r.isComplete;
    final (title, message, icon, color) = _texts(r, p);
    final left = r.pending > 0 ? filesText(r.pending) : null;
    final stats = <String>[
      'Copiados: ${formatCount(r.copied)}',
      'Ya existentes: ${formatCount(r.skipped)}',
      'Fallidos: ${formatCount(r.failed.length)}',
      if (left != null) 'Sin copiar: ${formatCount(r.pending)}',
    ];

    final canResume = vm.canResume;
    final primaryIsResume = r.isInterrupted && r.pending > 0;

    Widget openFolder({required bool primary}) {
      final label = const Text('Abrir carpeta');
      return primary
          ? FilledButton.icon(
              onPressed: vm.openResultFolder,
              icon: Icon(Icons.folder_open_outlined, size: scaledSize(context, 18)),
              label: label)
          : OutlinedButton.icon(
              onPressed: vm.openResultFolder,
              icon: Icon(Icons.folder_open_outlined, size: scaledSize(context, 18)),
              label: label);
    }

    final actions = <Widget>[
      if (primaryIsResume) ...[
        // Con un problema del PC, lo primero es cambiar de carpeta; «Seguir
        // copiando» queda para cuando se haya liberado espacio.
        if (r.stopReason != null)
          FilledButton(
              onPressed: vm.chooseDestination, child: const Text('Cambiar carpeta')),
        if (canResume)
          r.stopReason != null
              ? OutlinedButton(onPressed: vm.resumeCopy, child: const Text('Seguir copiando'))
              : FilledButton(onPressed: vm.resumeCopy, child: const Text('Seguir copiando')),
        if (r.copied > 0 || r.skipped > 0) openFolder(primary: !canResume && r.stopReason == null),
      ] else ...[
        openFolder(primary: true),
        if (vm.canRetry)
          OutlinedButton(onPressed: vm.resumeCopy, child: const Text('Reintentar')),
      ],
      TextButton(onPressed: vm.closeResult, child: Text(good ? 'Hecho' : 'Volver')),
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FirstLine(
                    style: text.titleLarge,
                    child: Icon(icon, color: color, size: scaledSize(context, 26))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(message, style: text.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Padding(
              padding: EdgeInsets.only(left: scaledSize(context, 38)),
              child: Wrap(
                spacing: 24,
                runSpacing: 4,
                children: [
                  for (final s in stats) Text(s, style: text.bodyMedium),
                ],
              ),
            ),
            if (r.failed.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(left: scaledSize(context, 38), top: 12),
                child: _FailedList(report: r),
              ),
            const SizedBox(height: 16),
            Padding(
              padding: EdgeInsets.only(left: scaledSize(context, 38)),
              child: Wrap(spacing: 10, runSpacing: 8, children: actions),
            ),
            if (primaryIsResume && !vm.deviceReady && r.deviceLost)
              Padding(
                padding: EdgeInsets.only(left: scaledSize(context, 38), top: 10),
                child: Text('«Seguir copiando» aparecerá cuando el móvil vuelva a estar listo.',
                    style: text.bodySmall),
              ),
            const SizedBox(height: 8),
            Divider(color: p.border),
          ],
        ),
      ),
    );
  }

  (String, String, IconData, Color) _texts(CopyReport r, AppPalette p) {
    final dest = r.destination;
    final left = filesText(r.pending);
    final saved = r.copied + r.skipped;
    final keep = saved > 0
        ? 'Lo que ya estaba copiado se conserva en $dest.'
        : 'No se ha copiado nada todavía.';

    if (r.stopReason != null) {
      final (t, i) = switch (r.stopReason!) {
        StopReason.diskFull => ('El disco de destino está lleno', Icons.storage_outlined),
        StopReason.destinationMissing =>
          ('No se encuentra la carpeta de destino', Icons.folder_off_outlined),
        StopReason.noPermission =>
          ('No se puede escribir en la carpeta de destino', Icons.lock_outline),
      };
      return (
        t,
        '${SafeCopier.stopMessages[r.stopReason!]} Quedan $left por copiar. $keep',
        i,
        p.danger
      );
    }
    if (r.deviceLost && vm.deviceReady) {
      return (
        'Móvil conectado de nuevo',
        'Quedan $left por copiar. $keep Pulsa «Seguir copiando»: continúa '
            'donde se quedó.',
        Icons.usb,
        p.ok
      );
    }
    if (r.deviceLost) {
      return (
        'Se ha desconectado el móvil',
        'Quedan $left por copiar. $keep Vuelve a conectarlo, desbloquéalo y '
            'pulsa «Seguir copiando»: continúa donde se quedó.',
        Icons.usb_off_outlined,
        p.warning
      );
    }
    if (r.cancelled) {
      return (
        'Copia cancelada',
        'Quedan $left por copiar. $keep Puedes seguir más tarde con la misma '
            'selección y empezará donde lo dejaste.',
        Icons.pause_circle_outline,
        p.warning
      );
    }
    if (r.failed.isNotEmpty) {
      return (
        'Copia terminada con problemas',
        '${filesText(r.failed.length)} no se ${r.failed.length == 1 ? 'ha' : 'han'} podido copiar. El resto está en $dest.',
        Icons.error_outline,
        p.warning
      );
    }
    if (r.copied == 0 && r.skipped > 0) {
      return (
        'Todo estaba ya copiado',
        'No ha hecho falta copiar nada: los ${filesText(r.skipped)} ya estaban en $dest.',
        Icons.check_circle_outline,
        p.ok
      );
    }
    return (
      'Copia terminada',
      'Se ${r.copied == 1 ? 'ha copiado' : 'han copiado'} ${filesText(r.copied)} en $dest.',
      Icons.check_circle_outline,
      p.ok
    );
  }
}

class _FailedList extends StatelessWidget {
  final CopyReport report;
  const _FailedList({required this.report});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final shown = report.failed.take(8).toList();
    final more = report.failed.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('No se han copiado:', style: text.titleSmall),
        const SizedBox(height: 4),
        for (final f in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: f.name, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              TextSpan(text: ' — ${f.message}', style: text.bodyMedium?.copyWith(color: p.muted)),
            ])),
          ),
        if (more > 0) Text('… y $more más.', style: text.bodySmall),
        Disclosure(
          title: 'Detalles técnicos',
          child: SelectableText(
            report.failed
                .map((f) => '${f.name}: ${f.detail ?? f.message}')
                .join('\n'),
            style: text.bodySmall,
          ),
        ),
      ],
    );
  }
}
