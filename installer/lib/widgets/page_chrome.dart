import 'package:flutter/material.dart';
import '../theme/installer_theme.dart';
import 'animated_orb.dart';
import 'step_dots.dart';

/// Common page wrapper — ambient orbs, optional bottom action bar, step dots.
class PageChrome extends StatelessWidget {
  final Widget child;
  final Widget? leading;
  final Widget? trailing;
  final int? currentStep;
  final int totalSteps;
  final bool dimOrbs;
  const PageChrome({
    super.key,
    required this.child,
    this.leading,
    this.trailing,
    this.currentStep,
    this.totalSteps = 5,
    this.dimOrbs = false,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: kSurfaceGradient),
      child: Stack(
        children: [
          // Drifting decorative orbs
          Opacity(
            opacity: dimOrbs ? 0.4 : 1.0,
            child: const Stack(
              children: [
                AnimatedOrb(
                  size: 360,
                  colors: [VybixColors.primary, VybixColors.primary],
                  start: Offset(-120, -100),
                  driftRadius: 32,
                  period: Duration(seconds: 16),
                ),
                AnimatedOrb(
                  size: 320,
                  colors: [VybixColors.accent, VybixColors.accent],
                  start: Offset(640, 360),
                  driftRadius: 30,
                  period: Duration(seconds: 19),
                ),
                AnimatedOrb(
                  size: 240,
                  colors: [VybixColors.cyan, VybixColors.cyan],
                  start: Offset(420, -90),
                  driftRadius: 24,
                  period: Duration(seconds: 22),
                ),
              ],
            ),
          ),
          // Frosted-glass content layer
          Positioned.fill(
            child: BackdropTint(
              child: Padding(
                padding: const EdgeInsets.all(36),
                child: Column(
                  children: [
                    Expanded(child: child),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        SizedBox(width: 140, child: leading ?? const SizedBox()),
                        Expanded(
                          child: currentStep == null
                              ? const SizedBox()
                              : StepDots(
                                  current: currentStep!,
                                  total: totalSteps,
                                ),
                        ),
                        SizedBox(
                            width: 200,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: trailing ?? const SizedBox(),
                            )),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BackdropTint extends StatelessWidget {
  final Widget child;
  const BackdropTint({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: VybixColors.bg.withValues(alpha: 0.55),
      ),
      child: child,
    );
  }
}
