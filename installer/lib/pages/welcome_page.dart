import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/install_state.dart';
import '../theme/installer_theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/page_chrome.dart';
import '../widgets/vybix_logo.dart';

class WelcomePage extends ConsumerStatefulWidget {
  const WelcomePage({super.key});
  @override
  ConsumerState<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends ConsumerState<WelcomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _logoCtrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  )..repeat();

  @override
  void dispose() {
    _logoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageChrome(
      currentStep: 0,
      trailing: GradientButton(
        label: 'Get started',
        icon: Icons.arrow_forward_rounded,
        onPressed: () => ref
            .read(stageProvider.notifier)
            .go(InstallStage.features),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _logoCtrl,
              builder: (_, _) => VybixLogo(
                size: 130,
                rotation: _logoCtrl.value * 0.4 - 0.2,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Welcome to',
              style: TextStyle(
                color: VybixColors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.5,
              ),
            ),
            const SizedBox(height: 6),
            ShaderMask(
              shaderCallback: (b) => kPrimaryGradient.createShader(b),
              child: const Text(
                'Vybix Smart Invoice',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 38,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.8,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const SizedBox(
              width: 540,
              child: Text(
                'The complete POS, billing, inventory & repair platform '
                'built for mobile and computer shops in Kerala.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: VybixColors.text,
                  fontSize: 15,
                  height: 1.55,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: VybixColors.surface.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: VybixColors.border),
              ),
              child: const Text(
                'v1.0.0  ·  by Vybix DevStudio Pvt Ltd',
                style: TextStyle(
                  color: VybixColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
