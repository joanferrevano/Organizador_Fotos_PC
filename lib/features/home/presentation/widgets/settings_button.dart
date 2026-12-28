import 'package:flutter/material.dart';

import '../home_view_model.dart';

/// Ajustes discretos: solo el tema (sistema, claro u oscuro).
class SettingsButton extends StatelessWidget {
  final HomeViewModel vm;
  const SettingsButton({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Ajustes',
      iconSize: MediaQuery.textScalerOf(context).scale(24),
      icon: const Icon(Icons.settings_outlined),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => _SettingsDialog(vm: vm),
      ),
    );
  }
}

class _SettingsDialog extends StatelessWidget {
  final HomeViewModel vm;
  const _SettingsDialog({required this.vm});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) => AlertDialog(
        title: const Text('Ajustes'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tema', style: text.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Sistema')),
                ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro')),
              ],
              selected: {vm.themeMode},
              onSelectionChanged: (s) => vm.setThemeMode(s.first),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }
}
