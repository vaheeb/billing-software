import 'package:flutter/material.dart';

/// Brand mark for SmartInvoice — modern fintech aesthetic.
///
/// Stack (bottom → top):
///   1. Squircle background with a 4-stop diagonal gradient
///      (indigo → violet → fuchsia → amber).
///   2. Soft inner glow at the top-left for a glassy feel.
///   3. Bold white stylised "S" stroked with rounded caps.
///   4. Cyan→emerald accent dot at the bottom-right tail of the S
///      — reads as "payment confirmed" / live ping.
///   5. Optional soft drop shadow underneath the whole tile.
///
/// Custom-painted so it scales crisply at any size (sidebar 38 px,
/// splash 84 px, onboarding hero 200 px) and shifts with theme.
class SmartInvoiceLogo extends StatelessWidget {
  /// Total square size in logical pixels.
  final double size;

  /// Optional override — defaults to size * 0.24 (modern squircle).
  final double? borderRadius;

  /// When true, paints a soft drop shadow below the tile.
  final bool shadow;

  const SmartInvoiceLogo({
    super.key,
    this.size = 56,
    this.borderRadius,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = borderRadius ?? size * 0.24;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        gradient: const LinearGradient(
          // Diagonal 4-stop gradient — vivid but balanced.
          colors: [
            Color(0xFF4F46E5), // deep indigo
            Color(0xFF7C3AED), // violet
            Color(0xFFDB2777), // fuchsia
            Color(0xFFF97316), // orange
          ],
          stops: [0.0, 0.42, 0.74, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.34),
                  blurRadius: size * 0.34,
                  offset: Offset(0, size * 0.08),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: CustomPaint(
          size: Size.square(size),
          painter: _LogoPainter(),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // ── Layer 1: glassy gloss — soft radial white at top-left ──
    final glossCenter = Offset(w * 0.28, h * 0.18);
    final glossRect = Rect.fromCircle(
      center: glossCenter,
      radius: w * 0.85,
    );
    final glossPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.35),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55],
      ).createShader(glossRect);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), glossPaint);

    // ── Layer 2: a single soft diagonal "speed" streak ──
    // A slim translucent capsule running TL → BR, behind the S — adds a
    // sense of motion without competing with the main mark.
    final streakPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..strokeWidth = w * 0.10
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(w * 0.05, h * 0.62),
      Offset(w * 0.55, h * 0.12),
      streakPaint,
    );

    // ── Layer 3: the bold stylised "S" ──
    // Two horizontal capsules + a connecting diagonal capsule. Reads as a
    // slightly italic S. White with a soft inner shadow.
    final s = _buildSPath(w, h);

    // Subtle drop shadow under the S for depth
    canvas.save();
    canvas.translate(0, h * 0.012);
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.018);
    canvas.drawPath(s, shadowPaint);
    canvas.restore();

    // The S itself, with a subtle vertical white→ice gradient
    final sPaint = Paint()
      ..shader = LinearGradient(
        colors: const [
          Color(0xFFFFFFFF),
          Color(0xFFE0E7FF), // very light indigo tint
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(s, sPaint);

    // ── Layer 4: accent pip at the bottom-right tail of the S ──
    final pipCenter = Offset(w * 0.795, h * 0.795);
    final pipR = w * 0.085;
    // Soft halo for separation
    canvas.drawCircle(
      pipCenter,
      pipR + w * 0.025,
      Paint()..color = Colors.white,
    );
    // Cyan→emerald gradient fill — like a "paid" / "live" indicator
    canvas.drawCircle(
      pipCenter,
      pipR,
      Paint()
        ..shader = LinearGradient(
          colors: const [
            Color(0xFF06B6D4), // cyan
            Color(0xFF10B981), // emerald
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromCircle(center: pipCenter, radius: pipR)),
    );
    // Tiny inner highlight on the pip
    canvas.drawCircle(
      pipCenter + Offset(-pipR * 0.32, -pipR * 0.32),
      pipR * 0.32,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  /// Build the bold stylised "S" as a filled shape.
  ///
  /// Composed of:
  ///   • a top horizontal rounded bar
  ///   • a diagonal connector tilting slightly forward
  ///   • a bottom horizontal rounded bar
  /// Each bar is a rounded rectangle. The connector is also a rounded
  /// rect rotated to bridge them. Intentionally not a true cubic-bezier
  /// S — this geometric construction reads cleaner at small sizes (16 px).
  Path _buildSPath(double w, double h) {
    final cx = w * 0.46;
    final barHalfW = w * 0.21;
    final barH = h * 0.135;
    final barRadius = Radius.circular(barH);

    // Top bar — sits a bit above center, anchored to the LEFT
    // (this is the "opening" of the S on top).
    final topBarRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx - w * 0.005, h * 0.30),
        width: barHalfW * 2,
        height: barH,
      ),
      barRadius,
    );

    // Bottom bar — sits below center, anchored to the RIGHT
    // (mirrors the top so we get the S sweep).
    final bottomBarRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx + w * 0.005, h * 0.70),
        width: barHalfW * 2,
        height: barH,
      ),
      barRadius,
    );

    // Diagonal connector — a tall rounded rect rotated, joining
    // the right end of the top bar to the left end of the bottom bar.
    final connector = Path();
    connector.addRRect(RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.50),
        width: barHalfW * 2 * 0.92,
        height: barH,
      ),
      barRadius,
    ));

    // Combine: top + connector + bottom into one path.
    final p = Path();
    p.addRRect(topBarRect);
    // Slightly rotate the connector for the "italic" feel.
    final m = Matrix4.identity()
      ..translateByDouble(cx, h * 0.50, 0, 1)
      ..rotateZ(-0.55) // ~-31° tilt
      ..translateByDouble(-cx, -h * 0.50, 0, 1);
    p.addPath(connector, Offset.zero, matrix4: m.storage);
    p.addRRect(bottomBarRect);
    return p;
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) => false;
}

/// Convenience helper — used wherever the logo sits next to a wordmark.
class SmartInvoiceWordmark extends StatelessWidget {
  final double height;
  final Color? color;
  const SmartInvoiceWordmark({
    super.key,
    this.height = 22,
    this.color,
  });
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SmartInvoiceLogo(size: height * 1.6, shadow: false),
        SizedBox(width: height * 0.45),
        Text(
          'SmartInvoice',
          style: TextStyle(
            fontSize: height,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: c,
          ),
        ),
      ],
    );
  }
}
