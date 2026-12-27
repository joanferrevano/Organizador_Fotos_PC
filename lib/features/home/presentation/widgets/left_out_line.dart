import 'package:flutter/material.dart';

import '../../../../core/copy/copy_models.dart';
import '../../../../core/copy/format.dart';
import '../../../../theme/app_theme.dart';
import '../home_view_model.dart';
import '../texts.dart';

/// Una línea discreta con lo que no se copia, y el detalle desplegable.
class LeftOutLine extends StatefulWidget {
  final HomeViewModel vm;
  const LeftOutLine({super.key, required this.vm});

  @override
  State<LeftOutLine> createState() => _LeftOutLineState();
}

class _LeftOutLineState extends State<LeftOutLine> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    final plan = widget.vm.preview;
    if (plan == null) return const SizedBox.shrink();
    final left = plan.leftOut;
    final extra = plan.duplicatesAvoided + plan.undatedExcluded;
    if (left.total == 0 && extra == 0) return const SizedBox.shrink();
    final p = context.palette;
    final text = Theme.of(context).textTheme;

    final lines = <String>[
      for (final r in LeftOutReason.values)
        if ((left.counts[r] ?? 0) > 0) '${formatCount(left.counts[r]!)} ${leftOutReasonText(r)}',
      if (plan.duplicatesAvoided > 0)
        '${formatCount(plan.duplicatesAvoided)} repetidos entre opciones: se copian una sola vez',
      if (plan.undatedExcluded > 0)
        '${formatCount(plan.undatedExcluded)} sin ninguna fecha: no entran al elegir fechas',
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                left.total > 0
                    ? 'Se dejan fuera ${filesText(left.total)} que no hacen falta. '
                    : 'Hay archivos que no se copian. ',
                style: text.bodySmall,
              ),
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => setState(() => open = !open),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(open ? 'Ocultar detalle' : 'Ver detalle',
                      style: text.bodySmall?.copyWith(
                          color: p.accent, decoration: TextDecoration.underline)),
                ),
              ),
            ],
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in lines) Text('· $l', style: text.bodySmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
