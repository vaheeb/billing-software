import 'package:flutter/material.dart';

import '../onboarding_screen.dart';

class CompleteIllustration extends StatelessWidget {
  final double parallax;
  const CompleteIllustration({super.key, required this.parallax});

  static const _features = <_Feature>[
    _Feature('GST Ready', Icons.receipt_long, Color(0xFF6366F1)),
    _Feature('Exchange', Icons.swap_horiz, Color(0xFFF59E0B)),
    _Feature('Multi-Branch', Icons.account_tree_rounded, Color(0xFFEC4899)),
    _Feature('Barcodes', Icons.qr_code_scanner, Color(0xFF06B6D4)),
    _Feature('Customers', Icons.people_alt_rounded, Color(0xFF8B5CF6)),
    _Feature('Roles', Icons.admin_panel_settings, Color(0xFF22C55E)),
  ];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Glow
            Container(
              width: 320,
              height: 320,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  Color(0x5522C55E),
                  Colors.transparent,
                ]),
              ),
            ),
            // Central hub
            Float(
              amplitude: 4,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF10B981),
                      Color(0xFF22C55E),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color:
                          const Color(0xFF22C55E).withValues(alpha: 0.55),
                      blurRadius: 36,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: const Icon(Icons.check_rounded,
                    color: Colors.white, size: 60),
              ),
            ),
            // Orbiting feature chips
            Positioned(
              top: 6,
              left: 24,
              child: Float(
                delay: 0.1,
                child: _FeaturePill(feature: _features[0]),
              ),
            ),
            Positioned(
              top: 30,
              right: 10,
              child: Float(
                delay: 0.4,
                child: _FeaturePill(feature: _features[1]),
              ),
            ),
            Positioned(
              left: 0,
              top: 140,
              child: Float(
                delay: 0.7,
                child: _FeaturePill(feature: _features[2]),
              ),
            ),
            Positioned(
              right: 4,
              top: 170,
              child: Float(
                delay: 0.2,
                child: _FeaturePill(feature: _features[3]),
              ),
            ),
            Positioned(
              bottom: 30,
              left: 40,
              child: Float(
                delay: 0.55,
                child: _FeaturePill(feature: _features[4]),
              ),
            ),
            Positioned(
              bottom: 6,
              right: 44,
              child: Float(
                delay: 0.8,
                child: _FeaturePill(feature: _features[5]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Feature {
  final String label;
  final IconData icon;
  final Color color;
  const _Feature(this.label, this.icon, this.color);
}

class _FeaturePill extends StatelessWidget {
  final _Feature feature;
  const _FeaturePill({required this.feature});

  @override
  Widget build(BuildContext context) {
    return OnboardCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      radius: 999,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: feature.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child:
                Icon(feature.icon, color: feature.color, size: 14),
          ),
          const SizedBox(width: 8),
          Text(feature.label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              )),
        ],
      ),
    );
  }
}
