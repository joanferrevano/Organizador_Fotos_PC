import 'package:flutter/material.dart';

import '../../../../core/copy/format.dart';
import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';

/// Barra de abajo: el botón dice lo que va a hacer y, si no se puede, por qué.
class CopyBar extends StatelessWidget {
  final HomeViewModel vm;
  const CopyBar({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final reason = vm.blockReason;
    final already = vm.estimate?.alreadyThereFiles ?? 0;
    final note = reason ??
        (already > 0
            ? '${filesText(already)} ya están en la carpeta de destino y se saltan.'
            : null);

    final button = FilledButton(
      onPressed: vm.canCopy ? vm.copyNow : null,
      child: Text(vm.copyLabel),
    );
    final message = note == null
        ? const SizedBox.shrink()
        : Text(note,
            style: text.bodySmall?.copyWith(
                color: reason == null ? p.muted : p.text));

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
            child: vm.analyzing ? const LinearProgressIndicator(minHeight: 3) : null,
          ),
          CenteredContent(
           child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: LayoutBuilder(builder: (context, c) {
              final narrow = c.maxWidth < 560;
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (note != null) ...[message, const SizedBox(height: 8)],
                    button,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: message),
                  const SizedBox(width: 16),
                  button,
                ],
              );
            }),
          )),
        ],
      ),
    );
  }
}
