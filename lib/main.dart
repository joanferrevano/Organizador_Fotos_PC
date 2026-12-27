import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/adb/adb_service.dart';
import 'features/home/presentation/home_page.dart';
import 'features/home/presentation/home_view_model.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const OrganizadorApp());
}

class OrganizadorApp extends StatelessWidget {
  const OrganizadorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => HomeViewModel(adb: ADBService()),
      child: Builder(
        builder: (context) => AppShell(
          themeMode: context.select<HomeViewModel, ThemeMode>((vm) => vm.themeMode),
        ),
      ),
    );
  }
}

/// MaterialApp con el tema claro u oscuro del sistema, todo en español.
class AppShell extends StatelessWidget {
  const AppShell({super.key, this.themeMode = ThemeMode.system});

  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Organizador de fotos',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const HomePage(),
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
