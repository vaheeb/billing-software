import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../onboarding_screen.dart';

class ImeiIllustration extends StatelessWidget {
  final double parallax;
  const ImeiIllustration({super.key, required this.parallax});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Glow
            Container(
              width: 300,
              height: 300,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  Color(0x558B5CF6),
                  Colors.transparent,
                ]),
              ),
            ),
            // Phone mock
            Float(amplitude: 6, child: const _PhoneMock()),
            // IMEI tag floating right
            Positioned(
              right: 0,
              top: 30,
              child: Float(
                amplitude: 5,
                delay: 0.3,
                child: OnboardCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  radius: 14,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6)
                              .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.qr_code_2,
                            color: Color(0xFF8B5CF6), size: 16),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('IMEI',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: context.palette.muted,
                                letterSpacing: 0.8,
                              )),
                          const SizedBox(height: 2),
                          const Text('3556 6412 8972',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              )),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Color chip
            Positioned(
              left: 0,
              top: 40,
              child: Float(
                amplitude: 4,
                delay: 0.6,
                child: OnboardCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  radius: 14,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [
                            Color(0xFF6366F1),
                            Color(0xFF22D3EE),
                          ]),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white, width: 2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('Blue · 128GB',
                          style: TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
            // Stock badge
            Positioned(
              bottom: 28,
              right: 10,
              child: Float(
                amplitude: 3,
                delay: 0.9,
                child: OnboardCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  radius: 999,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF22C55E),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('In stock',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhoneMock extends StatelessWidget {
  const _PhoneMock();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      height: 300,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1E1B4B),
            Color(0xFF4338CA),
            Color(0xFF8B5CF6),
          ],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.5),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Notch
          Container(
            width: 60,
            height: 16,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 24),
          // Screen content
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClipRect(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('iPhone 15',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        )),
                    const SizedBox(height: 3),
                    Text('Apple · 128 GB',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 10,
                        )),
                    const SizedBox(height: 12),
                    // Fake list rows — 3 fits comfortably in 300px phone
                    for (int i = 0; i < 3; i++) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFF22D3EE),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Flexible so the "title bar" yields width
                            // when the right "amount bar" is also
                            // present — fixes the right-side overflow
                            // on narrow screens.
                            Flexible(
                              child: Container(
                                height: 6,
                                decoration: BoxDecoration(
                                  color: Colors.white
                                      .withValues(alpha: 0.7),
                                  borderRadius:
                                      BorderRadius.circular(999),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 22,
                              height: 6,
                              decoration: BoxDecoration(
                                color:
                                    Colors.white.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i < 2) const SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
