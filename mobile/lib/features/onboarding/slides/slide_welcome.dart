import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../onboarding_screen.dart';

/// Welcome slide — 3 stacked product cards forming a "POS in your pocket" composition.
class WelcomeIllustration extends StatelessWidget {
  final double parallax;
  const WelcomeIllustration({super.key, required this.parallax});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Glow
            Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  VybixColors.primary.withValues(alpha: 0.28),
                  Colors.transparent,
                ]),
              ),
            ),
            // Back card — dashboard mini
            Positioned(
              top: 10,
              left: 16,
              right: 16,
              child: Transform.rotate(
                angle: -0.05,
                child: Float(
                  amplitude: 4,
                  delay: 0.3,
                  child: OnboardCard(
                    padding: const EdgeInsets.all(14),
                    child: _DashboardMini(),
                  ),
                ),
              ),
            ),
            // Front card — invoice
            Positioned(
              bottom: 20,
              child: Transform.rotate(
                angle: 0.03,
                child: Float(
                  amplitude: 6,
                  child: OnboardCard(
                    padding: const EdgeInsets.all(16),
                    child: _InvoiceMini(),
                  ),
                ),
              ),
            ),
            // Stack indicator floating pill
            Positioned(
              top: 40,
              right: 30,
              child: Float(
                amplitude: 4,
                delay: 0.7,
                child: _FloatingPill(
                  icon: Icons.trending_up,
                  label: '₹ 82,000',
                  sub: "Today's sales",
                  color: const Color(0xFF22C55E),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardMini extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [VybixColors.primary, VybixColors.accent]),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(width: 8),
            const Text('Sales Overview',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 12),
        // Fake bar chart
        SizedBox(
          height: 56,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final h in [0.45, 0.72, 0.55, 0.9, 0.7, 1.0, 0.85])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Container(
                      height: 56 * h,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            VybixColors.primary,
                            VybixColors.accent,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                  child: Text(d,
                      style: TextStyle(
                        fontSize: 9,
                        color: palette.muted,
                      )),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _InvoiceMini extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: 230,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: VybixColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('INV-1042',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: VybixColors.primary,
                    )),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF22C55E).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('PAID',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF22C55E),
                    )),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.surface2,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.smartphone, color: palette.muted, size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('iPhone 15',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    SizedBox(height: 2),
                    Text('128 GB · Blue',
                        style: TextStyle(fontSize: 11, color: Colors.grey)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: palette.border, height: 1),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.muted,
                    fontWeight: FontWeight.w600,
                  )),
              const Text('₹ 82,000',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }
}

class _FloatingPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sub;
  final Color color;
  const _FloatingPill({
    required this.icon,
    required this.label,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return OnboardCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      radius: 14,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 15),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w800)),
              Text(sub,
                  style: TextStyle(
                      fontSize: 10, color: context.palette.muted)),
            ],
          ),
        ],
      ),
    );
  }
}
