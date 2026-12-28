import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../../../ui/components.dart';
import '../home_view_model.dart';
import '../texts.dart';

/// «Fechas»: todo, hoy, un año, un mes o un día.
class DateSection extends StatelessWidget {
  final HomeViewModel vm;
  const DateSection({super.key, required this.vm});

  static const _labels = {
    DateMode.all: 'Todo',
    DateMode.today: 'Hoy',
    DateMode.year: 'Un año',
    DateMode.month: 'Un mes',
    DateMode.day: 'Un día',
  };

  @override
  Widget build(BuildContext context) {
    final nowYear = vm.clock().year;
    final years = [for (var y = nowYear; y >= nowYear - 12; y--) y];
    if (!years.contains(vm.year)) years.add(vm.year);

    return Section(
      title: 'Fechas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Chips(vm: vm),
          if (vm.dateMode == DateMode.year ||
              vm.dateMode == DateMode.month ||
              vm.dateMode == DateMode.day)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (vm.dateMode == DateMode.year || vm.dateMode == DateMode.month)
                    AppSelect<int>(
                      label: 'Año',
                      value: vm.year,
                      items: [
                        for (final y in years)
                          DropdownMenuItem(value: y, child: Text('$y')),
                      ],
                      onChanged: (v) => v == null ? null : vm.setYear(v),
                    ),
                  if (vm.dateMode == DateMode.month)
                    AppSelect<int>(
                      label: 'Mes',
                      value: vm.month,
                      items: [
                        for (var m = 1; m <= 12; m++)
                          DropdownMenuItem(
                              value: m,
                              child: Text(monthNames[m - 1][0].toUpperCase() +
                                  monthNames[m - 1].substring(1))),
                      ],
                      onChanged: (v) => v == null ? null : vm.setMonth(v),
                    ),
                  if (vm.dateMode == DateMode.day)
                    OutlinedButton.icon(
                      icon: Icon(Icons.calendar_today_outlined, size: scaledSize(context, 18)),
                      label: Text(dayText(vm.day)),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: vm.day,
                          firstDate: DateTime(2000),
                          lastDate: vm.clock(),
                          helpText: 'Elige el día',
                        );
                        if (picked != null) vm.setDay(picked);
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Las cinco opciones de fecha: en una sola fila si caben y, si no (letra
/// ampliada), en una cuadrícula de tres columnas con todas del mismo ancho.
class _Chips extends StatelessWidget {
  final HomeViewModel vm;
  const _Chips({required this.vm});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = Theme.of(context).textTheme.bodyMedium!;
    final style = base.copyWith(letterSpacing: 0);
    const gap = 8.0;
    const chrome = 36.0; // relleno y borde de cada chip
    final modes = DateMode.values;

    double textWidth(String t) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: style.copyWith(fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      return tp.width;
    }

    Widget chip(DateMode m) {
      final on = vm.dateMode == m;
      return ChoiceChip(
        label: SizedBox(
          width: double.infinity,
          child: Text(DateSection._labels[m]!, textAlign: TextAlign.center, maxLines: 1),
        ),
        selected: on,
        onSelected: (_) => vm.setDateMode(m),
        selectedColor: p.accent,
        side: BorderSide(color: on ? p.accent : p.border),
        labelStyle: style.copyWith(
            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
            color: on ? p.onAccent : p.text),
      );
    }

    return LayoutBuilder(builder: (context, c) {
      final widths = [for (final m in modes) textWidth(DateSection._labels[m]!) + chrome];
      final oneRow = widths.fold<double>(0, (a, w) => a + w) + gap * (modes.length - 1);
      if (oneRow <= c.maxWidth) {
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final m in modes)
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: widths[modes.indexOf(m)]),
              child: IntrinsicWidth(child: chip(m)),
            ),
        ]);
      }
      // Cuadrícula: tres por fila, mismo ancho para todas.
      final w = (c.maxWidth - gap * 2) / 3;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final m in modes) SizedBox(width: w, child: chip(m)),
      ]);
    });
  }
}
