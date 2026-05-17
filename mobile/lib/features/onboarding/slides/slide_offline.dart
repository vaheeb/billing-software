import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../onboarding_screen.dart';

class OfflineIllustration extends StatefulWidget {
  final double parallax;
  const OfflineIllustration({super.key, required this.parallax});

  @override
  State<OfflineIllustration> createState() => _OfflineIllustrationState();
}

class _OfflineIllustrationState extends State<OfflineIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: AspectRatio(
          aspectRatio: 1.1,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Glow
              Container(
                width: 300,
                height: 300,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    Color(0x6606B6D4),
                    Colors.transparent,
                  ]),
                ),
              ),
              // Cloud top
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Align(
                  child: Float(
                    amplitude: 5,
                    child: _CloudBadge(),
                  ),
                ),
              ),
              // Sync particles moving from device to cloud
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => CustomPaint(
                    painter: _ParticlesPainter(progress: _c.value),
                  ),
                ),
              ),
              // Device bottom
              Align(
                alignment: Alignment.bottomCenter,
                child: Float(
                  amplitude: 4,
                  delay: 0.5,
                  child: _DeviceWithInvoice(),
                ),
              ),
              // "Offline" badge on device
              Positioned(
                bottom: 90,
                right: 10,
                child: Float(
                  amplitude: 3,
                  delay: 0.2,
                  child: OnboardCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    radius: 999,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.wifi_off_rounded,
                            color: Color(0xFFEF4444), size: 14),
                        SizedBox(width: 6),
                        Text('Offline · Bill saved',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            )),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CloudBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return OnboardCard(
      padding:
          const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      radius: 22,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [
                Color(0xFF06B6D4),
                Color(0xFF0EA5E9),
              ]),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.cloud_sync_rounded,
                color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Vybix Cloud',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('Auto-syncs when online',
                  style: TextStyle(
                      fontSize: 10.5, color: context.palette.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeviceWithInvoice extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: const Color(0xFF06B6D4).withValues(alpha: 0.5), width: 2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF06B6D4).withValues(alpha: 0.5),
            blurRadius: 40,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFFEF4444),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              const Text('NEW BILL',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: Color(0xFF94A3B8),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  )),
              const Spacer(),
              Text('15:24',
                  style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: 0.6))),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.smartphone,
                    color: Color(0xFF22D3EE), size: 16),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Redmi Note 13',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700)),
                    SizedBox(height: 2),
                    Text('128 GB · Green',
                        style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 10.5)),
                  ],
                ),
              ),
              const Text('₹ 18,500',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 1, color: const Color(0xFF1E293B)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Subtotal',
                  style: TextStyle(
                      fontSize: 10.5,
                      color: Colors.white.withValues(alpha: 0.6))),
              const Text('₹ 18,500',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  )),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('GST 18%',
                  style: TextStyle(
                      fontSize: 10.5,
                      color: Colors.white.withValues(alpha: 0.6))),
              const Text('₹ 3,330',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  )),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total',
                  style: TextStyle(
                    color: Color(0xFF22D3EE),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  )),
              const Text('₹ 21,830',
                  style: TextStyle(
                    color: Color(0xFF22D3EE),
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  )),
            ],
          ),
        ],
      ),
    );
  }
}

class _ParticlesPainter extends CustomPainter {
  final double progress;
  _ParticlesPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF22D3EE);
    final paintFaded = Paint()..color = const Color(0x6622D3EE);
    final startX = size.width / 2;
    final endX = size.width / 2;
    final startY = size.height * 0.76;
    final endY = size.height * 0.18;

    for (int i = 0; i < 4; i++) {
      final t = ((progress + i * 0.25) % 1.0);
      final curve = Curves.easeInOutCubic.transform(t);
      final dx = startX + (endX - startX) * curve +
          math.sin(t * math.pi * 2) * 12;
      final dy = startY + (endY - startY) * curve;
      final r = (1 - (t - 0.5).abs() * 2).clamp(0.0, 1.0);
      canvas.drawCircle(Offset(dx, dy), 4 * r + 1, i % 2 == 0 ? paint : paintFaded);
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlesPainter old) =>
      old.progress != progress;
}
