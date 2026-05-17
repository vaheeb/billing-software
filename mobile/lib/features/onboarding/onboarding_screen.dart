import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import 'onboarding_state.dart';
import 'slides/slide_welcome.dart';
import 'slides/slide_imei.dart';
import 'slides/slide_offline.dart';
import 'slides/slide_complete.dart';

class _SlideSpec {
  final String title;
  final String subtitle;
  final List<Color> accents;
  final Widget Function(double progress) builder;
  const _SlideSpec({
    required this.title,
    required this.subtitle,
    required this.accents,
    required this.builder,
  });
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _pageController.addListener(() {
      setState(() => _page = _pageController.page ?? 0);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(onboardingSeenProvider.notifier).markSeen();
  }

  @override
  Widget build(BuildContext context) {
    final slides = <_SlideSpec>[
      _SlideSpec(
        title: 'Welcome to SmartInvoice',
        subtitle:
            'The complete billing platform for mobile shops, computer shops, and everything in between.',
        accents: const [VybixColors.primary, VybixColors.accent],
        builder: (p) => WelcomeIllustration(parallax: p),
      ),
      _SlideSpec(
        title: 'Track every IMEI & serial',
        subtitle:
            'Log each phone\'s IMEI, every laptop\'s serial, color, RAM and storage. Never lose a device again.',
        accents: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
        builder: (p) => ImeiIllustration(parallax: p),
      ),
      _SlideSpec(
        title: 'Bill offline. Sync later.',
        subtitle:
            'Works without internet. Invoices and stock sync automatically when you\'re back online.',
        accents: const [Color(0xFF06B6D4), Color(0xFF0EA5E9)],
        builder: (p) => OfflineIllustration(parallax: p),
      ),
      _SlideSpec(
        title: 'Everything you need',
        subtitle:
            'GST invoices, phone exchanges, multi-branch, staff roles, barcodes â€” all in one app.',
        accents: const [Color(0xFF22C55E), Color(0xFF10B981)],
        builder: (p) => CompleteIllustration(parallax: p),
      ),
    ];

    final currentIndex = _page.round().clamp(0, slides.length - 1);
    final isLast = currentIndex == slides.length - 1;

    return Scaffold(
      body: Stack(
        children: [
          // Animated gradient backdrop blending slide accents based on page.
          AnimatedBuilder(
            animation: _pageController,
            builder: (_, _) {
              final from = slides[currentIndex].accents;
              final next = slides[(currentIndex + 1).clamp(0, slides.length - 1)]
                  .accents;
              final t = (_page - currentIndex).abs();
              final c1 = Color.lerp(from[0], next[0], t) ?? from[0];
              final c2 = Color.lerp(from[1], next[1], t) ?? from[1];
              return _AnimatedBackdrop(accent1: c1, accent2: c2);
            },
          ),

          // Top bar: Skip
          Positioned(
            top: 16,
            right: 16,
            left: 16,
            child: Row(
              children: [
                const Spacer(),
                if (!isLast)
                  TextButton(
                    onPressed: _finish,
                    style: TextButton.styleFrom(
                      foregroundColor:
                          Theme.of(context).colorScheme.onSurface,
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Skip'),
                  ),
              ],
            ),
          ),

          // Content
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 48),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: slides.length,
                    itemBuilder: (context, i) {
                      final progress = (_page - i).clamp(-1.0, 1.0);
                      return _SlidePage(
                        spec: slides[i],
                        progress: progress,
                      );
                    },
                  ),
                ),
                _BottomBar(
                  total: slides.length,
                  page: _page,
                  isLast: isLast,
                  onNext: () {
                    if (isLast) {
                      _finish();
                    } else {
                      _pageController.nextPage(
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// â”€â”€â”€ Single slide page â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _SlidePage extends StatelessWidget {
  final _SlideSpec spec;
  final double progress;
  const _SlidePage({required this.spec, required this.progress});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // Parallax: illustration moves opposite of text slightly
    final illoOffset = -progress * 40;
    final textOffset = -progress * 80;
    final opacity = (1 - progress.abs()).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, c) {
        return SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: Column(
              children: [
                // Illustration area
                SizedBox(
                  height: (c.maxHeight * 0.58).clamp(260, 520),
                  child: Transform.translate(
                    offset: Offset(illoOffset, 0),
                    child: Opacity(
                      opacity: opacity,
                      child: spec.builder(progress),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Transform.translate(
                    offset: Offset(textOffset, 0),
                    child: Opacity(
                      opacity: opacity,
                      child: Column(
                        children: [
                          Text(
                            spec.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            spec.subtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.55,
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// â”€â”€â”€ Bottom bar: page dots + next button â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _BottomBar extends StatelessWidget {
  final int total;
  final double page;
  final bool isLast;
  final VoidCallback onNext;

  const _BottomBar({
    required this.total,
    required this.page,
    required this.isLast,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      child: Column(
        children: [
          _PageDots(total: total, page: page),
          const SizedBox(height: 20),
          SizedBox(
            height: 54,
            child: Material(
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              color: Colors.transparent,
              child: InkWell(
                onTap: onNext,
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(colors: [
                      VybixColors.primary,
                      Color(0xFF7C3AED),
                      VybixColors.accent,
                    ]),
                    boxShadow: [
                      BoxShadow(
                        color: VybixColors.primary.withValues(alpha: 0.4),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isLast ? 'Get started' : 'Next',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          isLast
                              ? Icons.rocket_launch_rounded
                              : Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  final int total;
  final double page;
  const _PageDots({required this.total, required this.page});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final distance = (page - i).abs().clamp(0.0, 1.0);
        final width = 10 + (1 - distance) * 22; // stretches for active
        final color = Color.lerp(
          context.palette.muted.withValues(alpha: 0.35),
          VybixColors.primary,
          1 - distance,
        )!;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: width,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(999),
          ),
        );
      }),
    );
  }
}

/// â”€â”€â”€ Backdrop: orbs + dot grid, blends per slide â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _AnimatedBackdrop extends StatelessWidget {
  final Color accent1;
  final Color accent2;
  const _AnimatedBackdrop({required this.accent1, required this.accent2});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: palette.bg)),
        _Orb(
          alignment: const Alignment(-0.9, -1.0),
          size: 520,
          color: accent1.withValues(alpha: isDark ? 0.38 : 0.22),
        ),
        _Orb(
          alignment: const Alignment(0.95, -0.85),
          size: 420,
          color: accent2.withValues(alpha: isDark ? 0.32 : 0.18),
        ),
        _Orb(
          alignment: const Alignment(-0.9, 1.0),
          size: 360,
          color: accent2.withValues(alpha: isDark ? 0.22 : 0.12),
        ),
        _Orb(
          alignment: const Alignment(0.95, 1.0),
          size: 440,
          color: accent1.withValues(alpha: isDark ? 0.28 : 0.16),
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: _DotGridPainter(
              color: palette.muted.withValues(alpha: isDark ? 0.06 : 0.10),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1.15,
                colors: [Colors.transparent, palette.bg.withValues(alpha: 0.6)],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Orb extends StatelessWidget {
  final Alignment alignment;
  final double size;
  final Color color;
  const _Orb({
    required this.alignment,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: alignment,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [color, color.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  final Color color;
  _DotGridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const step = 28.0;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter old) => old.color != color;
}

/// Helper used by slide widgets for consistent card styling.
class OnboardCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? color;
  const OnboardCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 18,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: color ?? palette.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.08),
            blurRadius: 30,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      padding: padding,
      child: child,
    );
  }
}

/// Small floating wiggle animation for decorative shapes.
class Float extends StatefulWidget {
  final Widget child;
  final double amplitude;
  final Duration period;
  final double delay;
  const Float({
    super.key,
    required this.child,
    this.amplitude = 4,
    this.period = const Duration(seconds: 3),
    this.delay = 0,
  });

  @override
  State<Float> createState() => _FloatState();
}

class _FloatState extends State<Float> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.period,
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = (_c.value + widget.delay) % 1.0;
        final dy = math.sin(t * math.pi * 2) * widget.amplitude;
        return Transform.translate(offset: Offset(0, dy), child: child);
      },
      child: widget.child,
    );
  }
}
