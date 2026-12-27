import 'package:flutter/material.dart';

import '../../../../core/adb/adb_client.dart';
import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';
import '../texts.dart';

/// Sin móvil o sin permiso: solo los 3 pasos para conectarlo. La pantalla
/// avanza sola en cuanto el móvil está listo.
class ConnectGuide extends StatelessWidget {
  final HomeViewModel vm;
  const ConnectGuide({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final status = vm.device?.status;

    if (status == DeviceStatus.adbMissing) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Notice(
          kind: NoticeKind.error,
          message: 'Falta un componente de la app para hablar con el móvil. '
              'Vuelve a instalar la app.',
        ),
      );
    }

    // Paso en el que está el usuario.
    final current = status == DeviceStatus.unauthorized ? 2 : 0;

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
              header: true,
              child: Text(vm.hasResult ? 'Vuelve a conectar el móvil' : 'Para empezar, conecta el móvil',
                  style: text.titleMedium)),
          const SizedBox(height: 12),
          for (var i = 0; i < connectSteps.length; i++)
            _Step(
              number: i + 1,
              text: connectSteps[i],
              done: i < current,
              active: i == current || (current == 0 && i == 1),
              child: i == 1
                  ? Disclosure(
                      title: 'Cómo activar la depuración USB',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var k = 0; k < usbDebuggingHowTo.length; k++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text('${k + 1}. ${usbDebuggingHowTo[k]}',
                                  style: text.bodySmall),
                            ),
                        ],
                      ),
                    )
                  : null,
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: p.muted),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text('Esta pantalla avanza sola cuando el móvil esté listo.',
                    style: text.bodySmall),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String text;
  final bool done;
  final bool active;
  final Widget? child;

  const _Step({
    required this.number,
    required this.text,
    required this.done,
    required this.active,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = Theme.of(context).textTheme;
    final fill = done || active ? p.accent : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: Border.all(color: done || active ? p.accent : p.border, width: 1.5),
            ),
            child: done
                ? Icon(Icons.check, size: 18, color: p.onAccent)
                : Text('$number',
                    style: style.bodyMedium?.copyWith(
                        color: active ? p.onAccent : p.muted,
                        fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(text,
                      style: style.bodyMedium?.copyWith(
                          color: done ? p.muted : p.text)),
                ),
                ?child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
