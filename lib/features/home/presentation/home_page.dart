import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../theme/app_theme.dart';
import '../../../ui/components.dart';
import 'home_view_model.dart';
import 'widgets/advanced_section.dart';
import 'widgets/copy_bar.dart';
import 'widgets/date_section.dart';
import 'widgets/destination_section.dart';
import 'widgets/left_out_line.dart';
import 'widgets/phone_status.dart';
import 'widgets/source_picker.dart';

/// La única pantalla: móvil, qué copiar, fechas, dónde guardar y Copiar.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<HomeViewModel>().init();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HomeViewModel>();
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final locked = !vm.deviceReady || vm.isBusy;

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
                        const SizedBox(height: 24),
                        Semantics(
                          header: true,
                          child: Text('Organizador de fotos', style: text.headlineSmall),
                        ),
                        const SizedBox(height: 4),
                        Text(
                            'Copia las fotos y vídeos de tu móvil al ordenador, ordenados por fecha.',
                            style: text.bodySmall),
                        const SizedBox(height: 12),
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
                        ExcludeFocus(
                          excluding: locked,
                          child: IgnorePointer(
                            ignoring: locked,
                            child: Opacity(
                              opacity: locked ? 0.5 : 1,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SourcePicker(vm: vm),
                                  LeftOutLine(vm: vm),
                                  DateSection(vm: vm),
                                  DestinationSection(vm: vm),
                                  AdvancedSection(vm: vm),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            CopyBar(vm: vm),
          ],
        ),
      ),
    );
  }
}
