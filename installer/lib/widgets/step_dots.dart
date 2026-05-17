import 'package:flutter/material.dart';
import '../theme/installer_theme.dart';

/// Five-step indicator dot row — current step is a wide gradient pill.
class StepDots extends StatelessWidget {
  final int current;
  final int total;
  const StepDots({super.key, required this.current, this.total = 5});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < total; i++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            width: i == current ? 26 : 7,
            height: 7,
            decoration: BoxDecoration(
              gradient: i == current ? kPrimaryGradient : null,
              color: i == current
                  ? null
                  : (i < current
                      ? VybixColors.primary.withValues(alpha: 0.45)
                      : VybixColors.surface2),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          if (i < total - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }
}
