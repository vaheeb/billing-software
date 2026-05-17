import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A drifting blurred gradient orb used as a decorative background element.
/// Each orb has its own slow sin/cos drift so the page never feels static.
class AnimatedOrb extends StatefulWidget {
  final double size;
  final List<Color> colors;
  final Offset start;
  final double driftRadius;
  final Duration period;
  const AnimatedOrb({
    super.key,
    required this.size,
    required this.colors,
    required this.start,
    this.driftRadius = 30,
    this.period = const Duration(seconds: 14),
  });

  @override
  State<AnimatedOrb> createState() => _AnimatedOrbState();
}

class _AnimatedOrbState extends State<AnimatedOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.period)
      ..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final t = _ctrl.value * 2 * math.pi;
        final dx = math.cos(t) * widget.driftRadius;
        final dy = math.sin(t) * widget.driftRadius;
        return Positioned(
          left: widget.start.dx + dx,
          top: widget.start.dy + dy,
          child: IgnorePointer(
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    widget.colors.first.withValues(alpha: 0.55),
                    widget.colors.last.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
