import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/install_paths.dart';
import '../state/install_state.dart';
import '../theme/installer_theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/page_chrome.dart';
import '../widgets/vybix_logo.dart';

class FinishPage extends ConsumerWidget {
  const FinishPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final failed = ref.watch(stageProvider) == InstallStage.failed;
    final progress = ref.watch(progressProvider);
    return PageChrome(
      currentStep: 4,
      trailing: failed
          ? GradientButton(
              label: 'Close',
              icon: Icons.close_rounded,
              onPressed: () => exit(1),
            )
          : GradientButton(
              label: 'Launch Vybix',
              icon: Icons.rocket_launch_rounded,
              onPressed: () async {
                await _launchApp();
                exit(0);
              },
            ),
      leading: failed
          ? null
          : GhostButton(
              label: 'Close',
              onPressed: () => exit(0),
            ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: failed
                        ? const RadialGradient(colors: [
                            Color(0x55EF4444),
                            Color(0x00000000),
                          ])
                        : const RadialGradient(colors: [
                            Color(0x5510B981),
                            Color(0x00000000),
                          ]),
                  ),
                ),
                if (!failed) const VybixLogo(size: 110),
                if (failed)
                  const Icon(
                    Icons.error_outline_rounded,
                    color: VybixColors.danger,
                    size: 96,
                  ),
              ],
            ),
            const SizedBox(height: 28),
            if (!failed) ...[
              ShaderMask(
                shaderCallback: (b) => kPrimaryGradient.createShader(b),
                child: const Text(
                  'You\'re ready to bill.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const SizedBox(
                width: 540,
                child: Text(
                  'Vybix Smart Invoice has been installed on this PC. '
                  'Hit "Launch Vybix" below to sign in and start your '
                  'first bill — it takes less than a minute.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: VybixColors.text,
                    fontSize: 14,
                    height: 1.55,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: VybixColors.surface.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: VybixColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.folder_rounded,
                        size: 14, color: VybixColors.muted),
                    const SizedBox(width: 6),
                    Text(
                      InstallPaths.installRoot(),
                      style: const TextStyle(
                        color: VybixColors.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              const Text(
                'Something went wrong',
                style: TextStyle(
                  color: VybixColors.danger,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 600,
                constraints: const BoxConstraints(maxHeight: 200),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VybixColors.surface.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: VybixColors.danger.withValues(alpha: 0.5)),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    progress.error ??
                        'Install was interrupted before completion.',
                    style: const TextStyle(
                      color: VybixColors.text,
                      fontSize: 12,
                      fontFamily: 'Consolas',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Take a screenshot and email it to support@vybix.in — we\'ll help.',
                style: TextStyle(
                  color: VybixColors.muted,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _launchApp() async {
    try {
      await Process.start(
        InstallPaths.exePath(),
        const [],
        workingDirectory: InstallPaths.installRoot(),
        mode: ProcessStartMode.detached,
      );
    } catch (_) {}
  }
}
