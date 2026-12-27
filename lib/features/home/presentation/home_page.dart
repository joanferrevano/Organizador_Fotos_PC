import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../theme/app_theme.dart';
import '../../../ui/components.dart';
import 'home_view_model.dart';
import 'widgets/advanced_section.dart';
import 'widgets/connect_guide.dart';
import 'widgets/copy_bar.dart';
import 'widgets/copy_progress.dart';
import 'widgets/result_panel.dart';
import 'widgets/settings_button.dart';
import 'widgets/date_section.dart';
import 'widgets/left_out_line.dart';
import 'widgets/phone_status.dart';
import 'widgets/source_picker.dart';

/// La única pantalla. Sin móvil: los pasos para conectarlo. Con móvil: qué
/// copiar y fechas (dos columnas si cabe) y, abajo, dónde guardar y Copiar.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scroll = ScrollController();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<HomeViewModel>().init();
    });
  }

  /// Cerrar la ventana a mitad de una copia pide confirmación y, si se
  /// confirma, para la copia limpiamente (sin dejar archivos a medias).
  Future<ui.AppExitResponse> _onExitRequested() async {
    final vm = context.read<HomeViewModel>();
    if (!vm.isBusy) return ui.AppExitResponse.exit;
    final leave = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Hay una copia en marcha'),
        content: const Text(
            'Si cierras ahora, la copia se detiene. Lo que ya está copiado se '
            'conserva y podrás seguir más tarde donde lo dejaste.'),
        actions: [
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Seguir copiando'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cerrar y parar la copia'),
          ),
        ],
      ),
    );
    if (leave != true) return ui.AppExitResponse.cancel;
    await vm.cancelAndWait();
    return ui.AppExitResponse.exit;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HomeViewModel>();
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final ready = vm.deviceReady;
    final wide = MediaQuery.sizeOf(context).width >= kWideBreakpoint;
    final showResult = vm.hasResult;

    // Cada columna es un grupo: Tab recorre una entera y luego la otra.
    final left = FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [SourcePicker(vm: vm), LeftOutLine(vm: vm)],
      ),
    );
    final right = FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [DateSection(vm: vm), AdvancedSection(vm: vm)],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Scrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: CenteredContent(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 20),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text('Organizador de fotos',
                                        style: text.headlineSmall),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                      'Copia las fotos y vídeos de tu móvil al ordenador, ordenados por fecha.',
                                      style: text.bodySmall),
                                ],
                              ),
                            ),
                            SettingsButton(vm: vm),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Divider(color: p.border),
                        PhoneStatus(vm: vm),
                        Divider(color: p.border),
                        if (vm.errorMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Notice(
                              kind: NoticeKind.error,
                              message: vm.errorMessage!,
                              detail: vm.errorDetail,
                            ),
                          ),
                        if (vm.phoneScreenError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Notice(
                              kind: NoticeKind.error,
                              message: vm.phoneScreenError!,
                              detail: vm.phoneScreenDetail,
                            ),
                          ),
                        if (showResult) ResultPanel(vm: vm),
                        if (vm.device != null && !ready)
                          ConnectGuide(vm: vm)
                        else if (ready && !showResult)
                          ExcludeFocus(
                            excluding: vm.isBusy,
                            child: IgnorePointer(
                              ignoring: vm.isBusy,
                              child: Opacity(
                                opacity: vm.isBusy ? 0.5 : 1,
                                child: wide
                                    ? Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Expanded(flex: 11, child: left),
                                          const SizedBox(width: 48),
                                          Expanded(flex: 9, child: right),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [left, right],
                                      ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (vm.isBusy)
              CopyProgressBar(vm: vm)
            else if (ready && !showResult)
              CopyBar(vm: vm),
          ],
        ),
      ),
    );
  }
}
