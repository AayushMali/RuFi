import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'providers/app_state.dart';
import 'screens/app_shell.dart';
import 'screens/auth_screen.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppStateProvider()..init(),
      child: const RuFiApp(),
    ),
  );
}

class RuFiApp extends StatelessWidget {
  const RuFiApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    return MaterialApp(
      title: 'RuFi',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildDarkTheme(state.activeTheme, state.activeAccentColor),
      builder: (context, child) => AnimatedTheme(
        data: Theme.of(context),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        child: child ?? const SizedBox.shrink(),
      ),
      home: state.initializing
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : state.user == null
              ? const AuthScreen()
              : const AppShell(),
    );
  }
}
