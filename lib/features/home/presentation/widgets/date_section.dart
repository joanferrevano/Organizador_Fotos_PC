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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in DateMode.values)
                ChoiceChip(
                  label: Text(_labels[m]!),
                  selected: vm.dateMode == m,
                  onSelected: (_) => vm.setDateMode(m),
                  selectedColor: context.palette.accent,
                  side: BorderSide(
                      color: vm.dateMode == m
                          ? context.palette.accent
                          : context.palette.border),
                  labelStyle: TextStyle(
                    fontSize: 15,
                    letterSpacing: 0,
                    fontWeight: vm.dateMode == m ? FontWeight.w600 : FontWeight.w400,
                    color: vm.dateMode == m
                        ? context.palette.onAccent
                        : context.palette.text,
                  ),
                ),
            ],
          ),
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
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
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
