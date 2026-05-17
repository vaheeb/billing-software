import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pages/features_page.dart';
import 'pages/finish_page.dart';
import 'pages/installing_page.dart';
import 'pages/permissions_page.dart';
import 'pages/welcome_page.dart';
import 'state/install_state.dart';
import 'theme/installer_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: VybixInstallerApp()));
}

class VybixInstallerApp extends StatelessWidget {
  const VybixInstallerApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vybix Smart Invoice Setup',
      debugShowCheckedModeBanner: false,
      theme: buildInstallerTheme(),
      home: const _Shell(),
    );
  }
}

class _Shell extends ConsumerWidget {
  const _Shell();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(stageProvider);
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) {
          final slide = Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(anim);
          return FadeTransition(
            opacity: anim,
            child: SlideTransition(position: slide, child: child),
          );
        },
        child: KeyedSubtree(
          key: ValueKey(stage),
          child: _pageFor(stage),
        ),
      ),
    );
  }

  Widget _pageFor(InstallStage s) {
    switch (s) {
      case InstallStage.welcome:
        return const WelcomePage();
      case InstallStage.features:
        return const FeaturesPage();
      case InstallStage.permissions:
        return const PermissionsPage();
      case InstallStage.installing:
        return const InstallingPage();
      case InstallStage.finished:
      case InstallStage.failed:
        return const FinishPage();
    }
  }
}
