import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/installer_theme.dart';

/// Custom-painted Vybix mark — same DNA as the splash logo on the main app.
/// A rounded square with a stylised "V" cut, using the brand gradient.
class VybixLogo extends StatelessWidget {
  final double size;
  final double rotation;
  const VybixLogo({super.key, this.size = 96, this.rotation = 0});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rotation,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LogoPainter()),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height);
    final radius = r * 0.26;
    final rect = Rect.fromLTWH(0, 0, r, r);

    // Outer rounded square — gradient fill
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          VybixColors.primary,
          VybixColors.accent2,
          VybixColors.accent,
        ],
      ).createShader(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      bg,
    );

    // Soft inner highlight
    final highlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.06);
    canvas.drawCircle(Offset(r * 0.32, r * 0.30), r * 0.20, highlight);

    // Stylised "V" — two diagonal strokes meeting at the bottom
    final pen = Paint()
      ..color = Colors.white
      ..strokeWidth = r * 0.10
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final pad = r * 0.22;
    final apex = Offset(r * 0.5, r - pad);
    canvas.drawLine(Offset(pad, pad * 1.05), apex, pen);
    canvas.drawLine(Offset(r - pad, pad * 1.05), apex, pen);

    // Tiny dot — the SmartInvoice "spark"
    final dot = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(r * 0.78, r * 0.30), r * 0.06, dot);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
