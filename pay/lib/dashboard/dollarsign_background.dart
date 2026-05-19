import 'package:flutter/material.dart';
import 'dart:math';

// ===== Dollar Sign Scribble Custom Painter =====

class DollarScribbleBackground extends StatelessWidget {
  const DollarScribbleBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: MediaQuery.of(context).size,
      painter: _DollarSignPainter(),
    );
  }
}

class _DollarSignPainter extends CustomPainter {
  // Rotate a point (x, y) around (cx, cy) by angle (radians)
  Offset _rotate(Offset point, Offset center, double angle) {
    final dx = point.dx - center.dx;
    final dy = point.dy - center.dy;
    final cosA = cos(angle);
    final sinA = sin(angle);
    final nx = dx * cosA - dy * sinA;
    final ny = dx * sinA + dy * cosA;
    return Offset(center.dx + nx, center.dy + ny);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(2025); // true randomness each run
    final numDollars = 35;
    final minSpacing = 55.0; // avoid overlap
    final placed = <Offset>[]; // track positions

    final colorOptions = [
      const Color.fromARGB(55, 34, 197, 94), // Greenish
      const Color.fromARGB(40, 59, 130, 246), // Blue
      const Color.fromARGB(40, 251, 191, 36), // Gold
    ];

    for (int i = 0; i < numDollars; i++) {
      // ---- Position with spacing check ----
      Offset pos;
      bool tooClose;
      int tries = 0;
      do {
        pos = Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        );
        tooClose = placed.any((p) => (p - pos).distance < minSpacing);
        tries++;
      } while (tooClose && tries < 15);
      placed.add(pos);

      // ---- Random transformations ----
      double scale = 0.7 + random.nextDouble() * 1.6;
      double rotate = random.nextDouble() * pi / 2 - pi / 4;

      final paint = Paint()
        ..color = colorOptions[random.nextInt(colorOptions.length)]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 + random.nextDouble() * 1.3
        ..strokeCap = StrokeCap.round;

      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(rotate);
      canvas.scale(scale);

      // ---- S-curve for dollar body ----
      final Path sCurve = Path();
      sCurve.moveTo(0, -22);
      sCurve.cubicTo(-15, -32, -15, -2, 0, 0); // pull left
      sCurve.cubicTo(15, 2, 15, 30, 0, 22); // pull right
      canvas.drawPath(sCurve, paint);

      // ---- Vertical line (rotated at midpoint) ----
      final double angle = -0.325; // ~ -8.5° anticlockwise
      final Offset top = Offset(0, -28);
      final Offset bottom = Offset(0, 28);
      final Offset mid = Offset(0, 0);

      final Offset rotatedTop = _rotate(top, mid, angle);
      final Offset rotatedBottom = _rotate(bottom, mid, angle);

      final Path vert = Path()
        ..moveTo(rotatedTop.dx, rotatedTop.dy)
        ..lineTo(rotatedBottom.dx, rotatedBottom.dy);

      canvas.drawPath(vert, paint);

      // ---- Optional scribble overlay ----
      if (random.nextBool()) {
        final scribblePaint = Paint()
          ..color = paint.color.withOpacity(0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = paint.strokeWidth * 0.7;

        final scribblePath = Path();
        scribblePath.moveTo(0, -19);
        scribblePath.cubicTo(7 + random.nextDouble() * 6, -25, 9, 0, 0, 0);
        scribblePath.cubicTo(-8 - random.nextDouble() * 6, 10, -3, 19, 0, 17);
        canvas.drawPath(scribblePath, scribblePaint);
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
